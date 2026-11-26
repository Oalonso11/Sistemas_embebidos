# Entrena la regresión, la evalúa y exporta coeficientes para la FPGA.
from pathlib import Path
import argparse, csv, sys, warnings
warnings.filterwarnings("ignore", category=UserWarning)
import numpy as np
from sklearn.linear_model import Ridge
from sklearn.tree import DecisionTreeClassifier
from sklearn.model_selection import GroupKFold
from sklearn.metrics import confusion_matrix, balanced_accuracy_score

ROOT = Path(__file__).resolve().parents[1]
LABELS = ['LOW_ALERT', 'REVIEW', 'AVOID']
TARGET = np.array([0.0, 0.5, 1.0])
COSTS = {'normal':   np.array([[0, 1, 2], [2, 0, 1], [3, 1, 0]]),
         'estricto': np.array([[0, 1, 2], [5, 0, 1], [10, 3, 0]])}
COST = COSTS['normal']
Q = 4096

def features_int(ph, turb, tds, temp):
    return np.array([min(abs(ph - 750) * 4, Q),
                     min((1023 - turb) * 4, Q),
                     min(tds * 4, Q),
                     min(abs(temp - 2500), Q)], dtype=np.int64)

def guard_int(ph, turb, tds, temp, status=0x0F):
    if (status & 0x0F) != 0x0F or (status >> 4) != 0 or ph > 1000 or turb > 1023 \
       or tds > 1000 or temp < -1000 or temp > 8500:
        return 3
    if ph < 550 or ph > 900 or turb < 450 or tds > 800 or temp > 4000:
        return 2
    if ph < 650 or ph > 850 or turb < 700 or tds > 500 or temp > 3300:
        return 1
    return None

def score_int(w_q, x_q):
    total = (int(w_q[0]) << 12) + int(np.dot(w_q[1:], x_q))
    return max(0, min(total >> 12, Q))

def level_from_score(s, t_rev, t_avd):
    return 2 if s >= t_avd else (1 if s >= t_rev else 0)

def load(path):
    with path.open(newline='', encoding='utf-8-sig') as f:
        rows = list(csv.DictReader(f))
    raw, y, g = [], [], []
    for i, r in enumerate(rows, 2):
        try:
            v = tuple(int(float(r[k])) for k in ('ph100', 'turb_adc', 'tds_ppm', 'temp100'))
            lab = LABELS.index(r['reference_label'].strip().upper())
        except (ValueError, KeyError) as e:
            sys.exit(f'Fila {i} inválida: {e}')
        raw.append(v); y.append(lab); g.append(r['source_id'].strip())
    return np.array(raw, dtype=np.int64), np.array(y), np.array(g)

def fit_ridge(X, y, alpha):
    m = Ridge(alpha=alpha).fit(X / Q, TARGET[y])
    w = np.rint(np.r_[m.intercept_, m.coef_] * Q).astype(np.int64)
    if np.any(np.abs(w) > 32767):
        raise ValueError('Pesos fuera de Q4.12 (±8). Revisa features o sube alpha.')
    return m, w

def tune_thresholds(scores, y):
    best = (np.inf, 1366, 2731)
    grid = range(64, Q, 32)
    for t1 in grid:
        for t2 in grid:
            if t2 <= t1: continue
            pred = np.where(scores >= t2, 2, np.where(scores >= t1, 1, 0))
            c = COST[y, pred].sum()
            if c < best[0]: best = (c, t1, t2)
    return best[1], best[2]

def system_predict(raw, model_level):
    out = []
    for r, ml in zip(raw, model_level):
        gl = guard_int(*r)
        out.append(gl if gl is not None else ml)
    return np.array(out)

def report(name, y, pred):
    valid = pred != 3
    cm = confusion_matrix(y, np.where(valid, pred, 2), labels=[0, 1, 2])
    false_low = int(((y > 0) & (pred == 0)).sum())
    recall = cm.diagonal() / np.maximum(cm.sum(1), 1)
    print(f'\n== {name} ==')
    print('          pred: LOW  REV  AVD   (INVALID contado como AVOID)')
    for i, l in enumerate(LABELS):
        print(f'  {l:>9}:   {cm[i,0]:4d} {cm[i,1]:4d} {cm[i,2]:4d}   recall={recall[i]:.2f}')
    print(f'  Balanced acc: {balanced_accuracy_score(y, np.where(valid, pred, 2)):.3f}'
          f' | Falsos LOW_ALERT: {false_low}/{int((y>0).sum())}'
          f' | Costo: {COST[y, np.where(valid, pred, 2)].sum()}')
    return false_low, COST[y, np.where(valid, pred, 2)].sum()

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('csv_path', type=Path)
    ap.add_argument('--alpha', type=float, default=0.1)
    ap.add_argument('--folds', type=int, default=5)
    ap.add_argument('--out-dir', type=Path, default=ROOT / 'fpga')
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--cost', choices=COSTS, default='normal')
    a = ap.parse_args()
    global COST
    COST = COSTS[a.cost]

    raw, y, g = load(a.csv_path)
    n_src = len(set(g))
    print(f'Muestras: {len(y)} | Fuentes: {n_src} | Clases: '
          + ', '.join(f'{l}={int((y==i).sum())}' for i, l in enumerate(LABELS)))
    if n_src < 3 or len(y) < 12:
        sys.exit('Mínimo para correr: 12 filas y 3 fuentes (no implica suficiencia estadística).')
    if any(s.upper().startswith('SYN') for s in g):
        print('!! DATOS SINTÉTICOS: solo prueban el pipeline. No reportar como resultado.')
    X = np.vstack([features_int(*r) for r in raw])
    model_mask = np.array([guard_int(*r) is None for r in raw])
    print(f'Filas que llegan al modelo (no disparan guardias): {model_mask.sum()}')

    k = min(a.folds, n_src)
    oof_rules, oof_ridge, oof_tree = (np.zeros(len(y), int) for _ in range(3))
    for tr, te in GroupKFold(n_splits=k).split(X, y, g):
        _, w = fit_ridge(X[tr], y[tr], a.alpha)
        s_tr = np.array([score_int(w, x) for x in X[tr]])
        t1, t2 = tune_thresholds(s_tr[model_mask[tr]], y[tr][model_mask[tr]]) \
                 if model_mask[tr].any() else (1366, 2731)
        s_te = np.array([score_int(w, x) for x in X[te]])
        oof_ridge[te] = system_predict(raw[te], [level_from_score(s, t1, t2) for s in s_te])
        tree = DecisionTreeClassifier(max_depth=3, class_weight='balanced',
                                      random_state=0).fit(X[tr], y[tr])
        oof_tree[te] = system_predict(raw[te], tree.predict(X[te]))
        oof_rules[te] = system_predict(raw[te], [0] * len(te))

    print(f'\nValidación cruzada GroupKFold (k={k}), resultados sobre fuentes NO vistas:')
    fl_a, c_a = report('A) Solo reglas (hardware actual)', y, oof_rules)
    fl_b, c_b = report('B) Guardias + Ridge Q4.12 (bit-exacto)', y, oof_ridge)
    fl_c, c_c = report('C) Guardias + árbol prof. 3 (referencia)', y, oof_tree)

    m, w = fit_ridge(X, y, a.alpha)
    t1, t2 = tune_thresholds(np.array([score_int(w, x) for x in X[model_mask]]),
                             y[model_mask]) if model_mask.any() else (1366, 2731)
    s_float = np.clip(m.predict(X / Q), 0, 1)
    s_fixed = np.array([score_int(w, x) for x in X]) / Q
    print(f'\nPesos Q4.12: BIAS={w[0]} PH={w[1]} TURB={w[2]} TDS={w[3]} TEMP={w[4]}')
    print(f'Umbrales: T_REVIEW={t1} ({t1/Q:.3f})  T_AVOID={t2} ({t2/Q:.3f})')
    print(f'Máx |flotante − Q4.12|: {np.max(np.abs(s_float - s_fixed)):.5f} (criterio ≤ 0.02)')

    ok = c_b <= c_a
    print('\nRESULTADO (informativo, no bloquea la exportación):',
          'el modelo iguala o mejora a las reglas → puedes probar MODEL_READY=1.'
          if ok else 'las reglas solas rinden mejor; el modelo queda como demo de hardware.')
    if c_c < c_b:
        print('Nota: el árbol supera a la regresión; documentarlo en el reporte (sección 8).')

    if a.dry_run:
        return
    names = ['BIAS_Q12', 'W_PH_Q12', 'W_TURB_Q12', 'W_TDS_Q12', 'W_TEMP_Q12']
    lines = ['// Pesos y umbrales Q4.12 generados por train_model.py.']
    lines += [f"localparam signed [15:0] {n} = {'-' if v < 0 else ''}16'sd{abs(v)};"
              for n, v in zip(names, w)]
    lines += [f"localparam [15:0] T_REVIEW_Q12 = 16'd{t1};",
              f"localparam [15:0] T_AVOID_Q12  = 16'd{t2};"]
    vh = a.out_dir / 'rtl/model_coeffs.vh'
    vh.write_text('\n'.join(lines) + '\n', encoding='utf-8')

    vec = a.out_dir / 'tb/model_vectors.hex'
    with vec.open('w') as f:
        for r, x in zip(raw, X):
            s = score_int(w, x)
            gl = guard_int(*r)
            st = gl if gl is not None else level_from_score(s, t1, t2)
            f.write(' '.join(f'{v & 0xFFFF:04x}' for v in (*r, s, st)) + '\n')
    print(f'Exportado: {vh}\nExportado: {vec} ({len(y)} vectores)')

if __name__ == '__main__':
    main()
