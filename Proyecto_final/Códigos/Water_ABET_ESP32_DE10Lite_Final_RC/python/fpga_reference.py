"""Bit-exact fixed-point oracle for hardware inference. NOT a potability determination."""
from dataclasses import dataclass
from protocol import Reading
Q=4096
WEIGHTS=(616,-3259,4969,4203,-9786)
T_REVIEW=1824
T_AVOID=1920
NAMES=('LOW_ALERT','REVIEW','AVOID','INVALID')

def feature_q12(r: Reading):
    return (min(abs(r.ph100-750)*4,Q),
            min((1023-r.turb_adc)*4,Q),
            min(r.tds_ppm*4,Q),
            min(abs(r.temp100-2500),Q))

def score_q12(r: Reading):
    x=feature_q12(r)
    accum=(WEIGHTS[0]<<12)+sum(a*b for a,b in zip(WEIGHTS[1:],x))
    return min(max(accum>>12,0),Q)

def decision_code(r: Reading):
    if (r.status!=0x0F or r.ph100>1000 or r.turb_adc>1023 or
        r.tds_ppm>1000 or not(-1000<=r.temp100<=8500)):
        return 3
    if (r.ph100<550 or r.ph100>900 or r.turb_adc<450 or
        r.tds_ppm>800 or r.temp100>4000):
        return 2
    if (r.ph100<650 or r.ph100>850 or r.turb_adc<700 or
        r.tds_ppm>500 or r.temp100>3300):
        return 1
    score=score_q12(r)
    return 2 if score>=T_AVOID else (1 if score>=T_REVIEW else 0)

def decision(r:Reading):
    return NAMES[decision_code(r)]
