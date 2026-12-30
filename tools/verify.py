"""Read-only IPA structural check. Does not perform Apple signing or launch."""
from pathlib import Path, PurePosixPath
import plistlib
import sys
import hashlib
from zipfile import ZipFile
import json

def require(ok, reason):
    if not ok:
        raise ValueError(reason)

def inspect_ipa(path, original=False):
    app = "Payload/LiveContainer.app/"
    with ZipFile(path) as z:
        names = z.namelist()
        require(len(set(names))==len(names), "duplicate zip member")
        require(all(not n.startswith(("/", "\\")) and ".." not in PurePosixPath(n).parts and "\\" not in n for n in names), "invalid member path")
        require(not any(n.lower().endswith((".p12",".mobiledevicepairing",".pfx",".mobileprovision",".privatekey",".pem")) for n in names), "unexpected sensitive file")
        require(z.testzip() is None, "failed archive CRC")
        def meta(folder):
            data=plistlib.loads(z.read(app+folder+"Info.plist"))
            exe=app+folder+data["CFBundleExecutable"]
            require(z.getinfo(exe).file_size>1024, "missing binary: "+exe)
            return data
        host=meta("")
        process=meta("PlugIns/LiveProcess.appex/")
        store=meta("Frameworks/SideStoreApp.framework/")
        support=meta("Frameworks/SideStoreSupport.framework/")
        ui=meta("Frameworks/LiveContainerSwiftUI.framework/")
        widget=meta("PlugIns/LiveWidgetExtension.appex/")
        for extra in ["ShareExtension", "LaunchAppExtension"]:
            meta("PlugIns/"+extra+".appex/")
        require(host["CFBundleIdentifier"]=="com.kdt.livecontainer", "different host")
        require(process["CFBundleIdentifier"]=="com.kdt.livecontainer.LiveProcess", "different extension")
        require(store["CFBundleIdentifier"].lower()=="com.sidestore.sidestore", "wrong store")
        require(widget["CFBundleIdentifier"]=="com.kdt.livecontainer.LiveWidget", "wrong widget")
        require("RefreshAllIntent" in host["INIntentsSupported"], "missing refresh intent")
        require("group.com.SideStore.SideStore" in host["ALTAppGroups"], "missing app group declaration")
        require(app+"Assets.car" in names, "missing compiled assets")
        if not original:
            require(host.get("PairDeckBuild")=="0.1.0" and host["CFBundleDisplayName"]=="并舟", "missing PairDeck branding")
            require(host["CFBundleShortVersionString"]=="3.8.18", "wrong LiveContainer")
            require("41ced8c" in store["CFBundleShortVersionString"], "wrong SideStore")
            sb=z.read(app+"Frameworks/SideStoreSupport.framework/"+support["CFBundleExecutable"])
            ub=z.read(app+"Frameworks/LiveContainerSwiftUI.framework/"+ui["CFBundleExecutable"])
            require(b"PairDeckRefreshService" in sb and b"performManualRefresh" in sb, "missing refresh service")
            require(b"pdPlaceInRect:" in ub and b"PairDeck" in ub and b"pdRequestRefresh" in ub, "missing window or refresh implementation")
            require(b"16SideStoreSupport20RefreshAllAppsIntentV" in z.read(app+"Metadata.appintents/extract.actionsdata"),"missing shortcut routing")
        return dict(name=host.get("CFBundleDisplayName"),identifier=host["CFBundleIdentifier"],
                    variant=host.get("PairDeckBuild","upstream"),livecontainer=host["CFBundleShortVersionString"],
                    sidestore=store["CFBundleShortVersionString"],liveprocess=process["CFBundleIdentifier"],
                    extensions=sorted(n.split("/")[-2] for n in names if n.startswith(app+"PlugIns/") and n.endswith(".appex/Info.plist")),
                    entries=len(names),bytes=path.stat().st_size,sha256=hashlib.sha256(path.read_bytes()).hexdigest())

if __name__=="__main__":
    print(json.dumps(inspect_ipa(Path(sys.argv[1]),"--baseline" in sys.argv),indent=2,ensure_ascii=False))
