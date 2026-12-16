import unittest
from candidate import gate, JOBS

class GateTest(unittest.TestCase):
    def test_only_successful_main_push_at_head(self):
        valid=dict(event='push',head_branch='main',head_sha='a'*40,path='.github/workflows/smartpot.yml',
                   status='completed',conclusion='success',run_number=40)
        jobs=[dict(name=j,conclusion='success') for j in JOBS]
        gate(valid,jobs,'a'*40)
        for k,v in dict(event='pull_request',head_branch='other',head_sha='0'*40,path='fork.yml',
                        status='queued',conclusion='failure',run_number=0).items():
            with self.assertRaises(ValueError):
                gate({**valid,k:v},jobs,'a'*40)
        for job in jobs:
            with self.assertRaises(ValueError):
                gate(valid,[j for j in jobs if j!=job],'a'*40)

if __name__=='__main__':
    unittest.main()
