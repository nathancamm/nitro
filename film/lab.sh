set -uo pipefail
[ -n "${3:-}" ] && cp film/pushed.kt.txt apps/android/app/src/main/kotlin/com/ardia/android/sync/DocumentSyncFolder.kt && echo "LAB code of the pushed commit"
curl -fsSL --retry 3 -o /tmp/nc.apk https://github.com/nextcloud/android/releases/download/35.1.1/nextcloud-files-generic-350010190.apk; ls -la /tmp/nc.apk
export NC_APK=/tmp/nc.apk; docker pull -q nextcloud:stable-apache
SLOW=${2:-} timeout 2700 python3 -B film/lab.py "$1"; echo "LAB exit $?"
