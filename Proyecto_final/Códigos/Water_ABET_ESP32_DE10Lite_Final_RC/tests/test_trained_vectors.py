import sys,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'python'))
from protocol import Reading, DEMO_CASES
from fpga_reference import score_q12,decision_code,decision

class ModelVectorsTest(unittest.TestCase):
 def test_5040_training_export_vectors(self):
  errors=[];n=0
  for line in (ROOT/'fpga/tb/model_vectors.hex').read_text().splitlines():
   ph,turb,tds,temp,expected_score,expected_class=[int(x,16) for x in line.split()]
   if temp>=32768:temp-=65536
   r=Reading(ph,turb,tds,temp,0x0F)
   if score_q12(r)!=expected_score or decision_code(r)!=expected_class:
     errors.append((n,score_q12(r),expected_score,decision_code(r),expected_class))
   n+=1
  self.assertEqual(n,5040)
  self.assertEqual(errors[:5],[])
 def test_demo_trained_model_exercises_three_classes(self):
  self.assertEqual([decision(x) for x in DEMO_CASES],
                   ['LOW_ALERT','REVIEW','AVOID','INVALID'])
 def test_fail_safe_guard_overrides_model(self):
  self.assertEqual(decision(Reading(450,900,50,2500,0x0F)),'AVOID')
  self.assertEqual(decision(Reading(725,900,50,2500,0x0E)),'INVALID')
if __name__=='__main__': unittest.main()
