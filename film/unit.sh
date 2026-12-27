set -uo pipefail
cat > /tmp/u.py <<'P'
import importlib.machinery, importlib.util, os, pathlib, sys
l = importlib.machinery.SourceFileLoader("fa", "scripts/agent/film-android"); fa = importlib.util.module_from_spec(importlib.util.spec_from_loader("fa", l)); l.exec_module(fa)
fa.OUT.mkdir(parents=True, exist_ok=True); fa.install_sdk(pathlib.Path(os.environ["ANDROID_HOME"]), "35")
fa.run([fa.ROOT / "scripts/mobile/build-android-core.sh", "--abi", "x86_64"], fa.OUT / "core.log", limit=1800, cwd=fa.ROOT)
P
python3 -B /tmp/u.py; echo "UNIT core exit $?"
F=$PWD/apps/android/app/src/main/kotlin/com/ardia/android/sync/DocumentSyncFolder.kt
t() { (cd apps/android && timeout 1200 ./gradlew --console=plain -Pardia.core.abis=x86_64 -Pardia.core.prebuilt=true -PardiaBuildRoot=$RUNNER_TEMP/u -x buildArdiaCore :app:testDebugUnitTest --tests '*DocumentSyncFolderTest*' --tests '*LeftoversTest*') > /tmp/$1.log 2>&1; echo "UNIT $1 exit $?"; grep -E "^e: |FAILED|AssertionError|Exception|tests completed|at com.ardia" /tmp/$1.log | cut -c1-260 | sed 's/^/UNIT    /' | head -40; python3 - <<'P'
import glob,os,re
for f in glob.glob(os.environ["RUNNER_TEMP"]+"/u/**/TEST-*sync.*Test.xml",recursive=True):
    s=open(f).read(); print("UNIT   ",re.search(r"<testsuite [^>]*",s)[0][:200]); [print("UNIT   ",m[:260]) for m in re.findall(r'<failure message="([^"]*)',s)]
P
}
t fixed; cp $F /tmp/keep
plant() { python3 - "$F" "$2" "$3" <<'P'
import sys
f,o,n=sys.argv[1:]; s=open(f).read(); assert s.count(o)==1,(o,s.count(o)); open(f,"w").write(s.replace(o,n))
P
cmp -s $F /tmp/keep && echo "UNIT $1 NOT PLANTED"
t "$1"; cp /tmp/keep $F; }
G=${F%/*}/Leftovers.kt; cp $G /tmp/keepG
plantL() { F0=$F; F=$G; cp $G /tmp/keep; plant "$@"; F=$F0; cp $F /tmp/keep; }
plant fault-never-tries-again 'if (now() >= tidiesAt) {' 'if (false) {'
plant fault-tries-all-the-time 'if (stuck != null) tidiesAt = now() + TIDY_AGAIN_MS' ''
plant fault-shows-the-leftover 'if (item.id in unfinished) continue' ''
plant fault-any-name '&& it.name == entry.name ' ''
plant fault-any-id 'it.id == entry.id && ' ''
plant fault-no-is-taken-for-yes 'if (!erase(id)) remember(parent, id, name)' 'runCatching { deleteDocument(id) }.onFailure { if (it !is IOException) remember(parent, id, name) }'
plant fault-a-late-create-is-forgotten 'if (!gone) remember(parent, DocumentsContract.getDocumentId(made), name)' ''
plant fault-uses-the-name-again ' || leftovers.of(place.treeUri, parent).any { it.name == wanted }' ''
plant fault-remembers-a-handed-over-file 'if (handover.compareAndSet(Handover.Writing, Handover.Discarded)) discard(parent, target.id, target.name)' 'if (handover.compareAndSet(Handover.Writing, Handover.Discarded)) discard(parent, target.id, target.name) else remember(parent, target.id, target.name)'
plantL fault-is-not-saved 'DurableFile.write(target,' 'Unit; if (false) DurableFile.write(target,'
plantL fault-grows-forever 'while (entries.size > MOST) entries.remove(entries.first())' ''
plantL fault-keeps-an-empty-file 'if (entries.isEmpty()) {' 'if (false) {'
plantL fault-forgets-every-folder 'entries.filter { it.tree == tree })' 'entries.toList())'
