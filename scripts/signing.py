"""アプリ本体と赤いボタンの2つを Apple に登録し、署名用のプロファイルを用意する。
Codemagic の中だけで動く。証明書は、ios_signing で入った既存のものをそのまま使う(新しくは作らない)。"""
import json, pathlib, plistlib, subprocess, sys

APPS = [("com.shu39a.matte", "Matte"), ("com.shu39a.matte.widget", "MatteWidget")]


def asc(*args):
    r = subprocess.run(["app-store-connect", *args, "--json"], stdout=subprocess.PIPE, text=True)
    if r.returncode:
        sys.exit(f"失敗しました: app-store-connect {' '.join(args)}")
    return json.loads(r.stdout or "[]")


def items(x):
    return x if isinstance(x, list) else [x]


def installed_serial():
    home = pathlib.Path.home()
    for d in ("Library/MobileDevice/Provisioning Profiles", "Library/Developer/Xcode/UserData/Provisioning Profiles"):
        for p in (home / d).glob("*.mobileprovision"):
            data = plistlib.loads(subprocess.run(["security", "cms", "-D", "-i", str(p)], stdout=subprocess.PIPE, check=True).stdout)
            for cert in data.get("DeveloperCertificates", []):
                out = subprocess.run(["openssl", "x509", "-inform", "DER", "-noout", "-serial"], input=cert, stdout=subprocess.PIPE, check=True)
                return out.stdout.decode().strip().split("=")[1].lstrip("0").upper()
    sys.exit("入っている証明書が見つかりません")


serial = installed_serial()
cert = next((c for c in items(asc("certificates", "list"))
             if c["attributes"]["serialNumber"].lstrip("0").upper() == serial), None)
if not cert:
    sys.exit("Apple の一覧に、同じ証明書が見つかりません")

for bundle, name in APPS:
    found = items(asc("bundle-ids", "list", "--bundle-id-identifier", bundle, "--strict-match-identifier"))
    if found:
        print("登録済み:", bundle)
    else:
        found = items(asc("bundle-ids", "create", bundle, "--name", name, "--platform", "IOS"))
        print("登録しました:", bundle)
    title = f"{name} store {serial[-8:]}"
    if items(asc("profiles", "list", "--name", title, "--type", "IOS_APP_STORE", "--state", "ACTIVE", "--save")):
        print("プロファイルあり:", title)
    else:
        asc("profiles", "create", found[0]["id"], "--certificate-ids", cert["id"], "--type", "IOS_APP_STORE", "--name", title, "--save")
        print("プロファイルを作りました:", title)
