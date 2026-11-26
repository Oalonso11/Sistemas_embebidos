# Convierte un dataset público al formato de train_model.py.
import argparse, csv, math, random, re, sys
from collections import Counter
from pathlib import Path

def find(cols, pattern, given):
    if given:
        if given not in cols: sys.exit(f'No existe la columna "{given}". Hay: {cols}')
        return given
    for c in cols:
        if re.search(pattern, c, re.I): return c
    return None

def ntu_to_adc(ntu):
    ntu = min(max(ntu, 0.0), 3000.0)
    a, b, c = -1120.4, 5742.3, -4352.9 - ntu
    v = (-b - math.sqrt(b * b - 4 * a * c)) / (2 * a)
    return int(round(min(max(v, 0), 5) / 5 * 1023))

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('src', type=Path); ap.add_argument('dst', type=Path, nargs='?')
    ap.add_argument('--inspect', action='store_true')
    for k in ('ph', 'tds', 'turb', 'temp', 'label', 'source'):
        ap.add_argument(f'--{k}-col')
    ap.add_argument('--label-map', help='"valor=LOW_ALERT,valor=AVOID,..."')
    ap.add_argument('--block-groups', type=int, default=0,
                    help='Sin columna de fuente: agrupa cada N filas consecutivas (evita mezclar lecturas casi idénticas).')
    ap.add_argument('--max-rows', type=int, default=5000)
    a = ap.parse_args()

    with a.src.open(newline='', encoding='utf-8-sig') as f:
        rows = list(csv.DictReader(f))
    cols = list(rows[0].keys())
    c = dict(ph=find(cols, r'^ph', a.ph_col), tds=find(cols, r'tds|dissolved|solids', a.tds_col),
             turb=find(cols, r'turb', a.turb_col), temp=find(cols, r'temp', a.temp_col),
             label=find(cols, r'label|class|potab|quality|safe', a.label_col),
             source=find(cols, r'source|site|location|fuente', a.source_col))
    print('Columnas:', cols); print('Detectadas:', c)
    if c['label']:
        print('Valores de etiqueta:', Counter(r[c['label']] for r in rows).most_common(10))
    if a.inspect or not a.dst: return
    missing = [k for k in ('ph', 'tds', 'turb', 'temp', 'label') if not c[k]]
    if missing: sys.exit(f'Faltan columnas {missing}; indícalas con --<nombre>-col')
    if not a.label_map: sys.exit('Indica --label-map (usa --inspect para ver los valores).')
    lmap = dict(kv.split('=') for kv in a.label_map.split(','))
    if not c['source'] and not a.block_groups:
        sys.exit('No hay columna de fuente: usa --source-col o --block-groups N.')

    out, skipped = [], 0
    for i, r in enumerate(rows):
        try:
            lab = lmap[r[c['label']].strip()]
            ph, tds = float(r[c['ph']]), float(r[c['tds']])
            ntu, t = float(r[c['turb']]), float(r[c['temp']])
        except (KeyError, ValueError):
            skipped += 1; continue
        src = r[c['source']] if c['source'] else f'B{i // a.block_groups:05d}'
        out.append(dict(sample_id=i, source_id=src,
                        ph100=int(round(min(max(ph, 0), 10) * 100)),
                        turb_adc=ntu_to_adc(ntu),
                        tds_ppm=int(round(min(max(tds, 0), 1000))),
                        temp100=int(round(min(max(t, -10), 85) * 100)),
                        reference_label=lab, reference_method=f'publico:{a.src.name}',
                        calibration_log='ver fuente original'))
    if len(out) > a.max_rows:
        random.seed(0)
        by = {}
        for r in out: by.setdefault(r['source_id'], []).append(r)
        frac = a.max_rows / len(out)
        out = [r for g in by.values() for r in random.sample(g, max(1, round(len(g) * frac)))]
    with a.dst.open('w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=out[0].keys()); w.writeheader(); w.writerows(out)
    print(f'{len(out)} filas -> {a.dst} (omitidas: {skipped}) | fuentes: {len({r["source_id"] for r in out})}')
    print('Etiquetas:', Counter(r['reference_label'] for r in out))

if __name__ == '__main__':
    main()
