set -uo pipefail
curl -fsSL --retry 3 -o /tmp/nc.apk https://github.com/nextcloud/android/releases/download/35.1.1/nextcloud-files-generic-350010190.apk
export NC_APK=/tmp/nc.apk JAVA_HOME=$JAVA_HOME_17_X64 ARDIA_MOBILE_PROFILE=mobile-ci; docker pull -q nextcloud:stable-apache
SLOW=1 timeout 3000 python3 -B film/film.py "$1"; echo "FILM exit $?"
