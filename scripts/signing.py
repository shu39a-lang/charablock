"""アプリを Apple に登録し、署名用のプロファイルを用意する。
Codemagic の中だけで動く。証明書は、ios_signing で入った既存のものをそのまま使う(新しくは作らない)。"""
import json, pathlib, plistlib, subprocess, sys

APPS = [("com.shu39a.kotaeru", "Kotaeru")]


def asc(*args):
    r = subprocess.run(["app-store-connect", *args, "--json"], stdout=subprocess.PIPE, text=True)
    if r.returncode:
        sys.exit(f"失敗しました: app-store-connect {' '.join(args)}")
    return json.loads(r.stdout or "[]")


def items(x):
    return x if isinstance(x, list) else [x]


CONTAINER = "iCloud.com.shu39a.kotaeru"


def profiles():
    home = pathlib.Path.home()
    return [p for d in ("Library/MobileDevice/Provisioning Profiles", "Library/Developer/Xcode/UserData/Provisioning Profiles")
            for p in (home / d).glob("*.mobileprovision")]


def read(p):
    return plistlib.loads(subprocess.run(["security", "cms", "-D", "-i", str(p)], stdout=subprocess.PIPE, check=True).stdout)


def lacking(title):
    e = next((read(p)["Entitlements"] for p in profiles() if read(p).get("Name") == title), {})
    out = []
    if CONTAINER not in e.get("com.apple.developer.icloud-container-identifiers", []):
        out.append("iCloud(置き場所 " + CONTAINER + ")")
    if "aps-environment" not in e:
        out.append("お知らせ(Push Notifications)")
    return out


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
    title = f"{name} link {serial[-8:]}"
    for again in (False, True):
        have = items(asc("profiles", "list", "--name", title, "--type", "IOS_APP_STORE", "--state", "ACTIVE", "--save"))
        if not have:
            asc("profiles", "create", found[0]["id"], "--certificate-ids", cert["id"], "--type", "IOS_APP_STORE", "--name", title, "--save")
            print("プロファイルを作りました:", title)
        missing = lacking(title)
        if not missing:
            print("プロファイルよし:", title)
            break
        if again:
            sys.exit("Appleのサイトの設定がまだです。足りないもの: " + "、".join(missing))
        # 設定を変える前に作ったものかもしれないので、一度だけ作り直す
        for p in items(asc("profiles", "list", "--name", title, "--type", "IOS_APP_STORE")):
            subprocess.run(["app-store-connect", "profiles", "delete", p["id"]], check=True)
        for f in profiles():
            if read(f).get("Name") == title:
                f.unlink()
