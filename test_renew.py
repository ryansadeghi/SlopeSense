from unittest import TestCase,main
from unittest.mock import patch
import tempfile, json, datetime, plistlib
from pathlib import Path
import renew as r

class Tests(TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.record=dict(team="T",bundle="ca.test",udid="123",source="known",expiry=1000)
        self.file=Path(tmp.name)/"state.json"
        self.file.write_text(json.dumps(self.record))
        for k,v in dict(STATE=self.file,now=lambda:0,digest=lambda:"known").items():
            p=patch.object(r,k,v)
            p.start()
            self.addCleanup(p.stop)
        for k in ("build","install"):
            p=patch.object(r,k)
            setattr(self,k,p.start())
            self.addCleanup(p.stop)
        self.build.return_value=("app",dict(self.record,expiry=600000))
    def test_skip(self):
        r.renew(dict(self.record,expiry=500000),"123")
        self.build.assert_not_called()
    def test_same(self):
        self.build.return_value=("app",self.record)
        with self.assertRaises(ValueError): r.renew(self.record,"123")
        self.install.assert_not_called()
    def test_success(self):
        r.renew(self.record,"123")
        self.install.assert_called_once_with("123","app")
        self.assertEqual(json.loads(self.file.read_text())["expiry"],600000)
    def test_failed_install(self):
        self.install.side_effect=ValueError("offline")
        with self.assertRaises(ValueError): r.renew(self.record,"123")
        self.assertEqual(json.loads(self.file.read_text()),self.record)
    def test_timeout(self):
        self.build.side_effect=r.sp.TimeoutExpired("xcodebuild",25)
        with self.assertRaises(r.sp.TimeoutExpired): r.renew(self.record,"123")
        self.install.assert_not_called()
    def test_changed_source(self):
        with self.assertRaises(ValueError): r.renew(dict(self.record,source="other"),"123")
        self.build.assert_not_called()
    def test_profile(self):
        profile=dict(TeamIdentifier=["T"],ApplicationIdentifierPrefix=["T"],
          Entitlements={"application-identifier":"T.ca.test"},ProvisionedDevices=["123"],
          ExpirationDate=datetime.datetime.utcfromtimestamp(500000))
        def check(device="123",old=self.record,clock=0):
            return r.validate(dict(CFBundleIdentifier="ca.test"),profile,device,old,clock)
        self.assertEqual(check()["expiry"],500000)
        with self.assertRaises(ValueError): check("456")
        with self.assertRaises(ValueError): check(old=dict(self.record,team="Y"))
        with self.assertRaises(ValueError): check(clock=500000)
    def test_schedule(self):
        self.assertEqual(plistlib.loads(plistlib.dumps(r.agent()))["StartInterval"],21600)
if __name__=="__main__": main()
