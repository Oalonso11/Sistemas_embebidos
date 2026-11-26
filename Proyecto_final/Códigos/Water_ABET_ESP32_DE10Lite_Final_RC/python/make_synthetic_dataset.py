# Genera datos sintéticos solo para probar el pipeline.
import csv, sys
import numpy as np
rng = np.random.default_rng(7)
rows = []
for s in range(15):
    base_ph = rng.uniform(6.0, 9.2); base_ntu = rng.gamma(1.5, 3); base_tds = rng.uniform(80, 900)
    bias_ph = rng.normal(0, 0.15)
    for j in range(rng.integers(4, 8)):
        ph = base_ph + rng.normal(0, 0.25); ntu = max(0, base_ntu + rng.normal(0, 1.5))
        tds = max(0, base_tds + rng.normal(0, 40)); t = rng.uniform(16, 34)
        dev = max(abs(ph - 7.5) - 1.0, 0) / 0.5 + max(ntu - 4, 0) / 4 + max(tds - 600, 0) / 250
        label = 'AVOID' if dev > 1.5 else ('REVIEW' if dev > 0.3 else 'LOW_ALERT')
        for _ in range(3):
            rows.append(dict(
                sample_id=f'SYN-{s:02d}-{j}', source_id=f'SYN-{s:02d}',
                ph100=int(round((ph + bias_ph + rng.normal(0, 0.05)) * 100)),
                turb_adc=int(np.clip(1000 - 22 * ntu + rng.normal(0, 12), 0, 1023)),
                tds_ppm=int(np.clip(tds * (1 + 0.02 * (t - 25)) + rng.normal(0, 15), 0, 1000)),
                temp100=int(round(t * 100)), reference_label=label,
                reference_method='SINTETICO', calibration_log='SINTETICO'))
out = sys.argv[1] if len(sys.argv) > 1 else 'synthetic_smoke_test.csv'
with open(out, 'w', newline='') as f:
    w = csv.DictWriter(f, fieldnames=rows[0].keys()); w.writeheader(); w.writerows(rows)
print(f'{len(rows)} filas sintéticas -> {out}')
