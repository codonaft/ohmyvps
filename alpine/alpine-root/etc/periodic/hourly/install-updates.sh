#!/usr/bin/env bash

APKS=(
  i2pd
  nginx
  openssh
  tinyproxy
  tor
)

source /etc/profile.d/99local.sh

declare -Ag version_signatures
declare -Ag services

installed_apks() {
  apk list --installed | grep -E "^$1-[0-9]{1,}" | awk '{print $1}'
}

apks_version_signature() {
  installed_apks "$1" | sha256sum -
}

apks_changed() {
  [[ "${version_signatures[$1]}" != $(apks_version_signature "$1") ]]
}

script_name=$(basename "$0")
if [[ $(ps uax | grep "sh .*/${script_name}" | grep -v grep | wc -l) -gt '2' ]] ; then
  logger "${script_name} is already running"
  exit 1
fi

logger "${script_name}"

services[openssh]='sshd'
for i in "${APKS[@]}" ; do
  version_signatures["$i"]=$(apks_version_signature "$i")
  [ "${services[$i]}" = '' ] && services["$i"]="$i"
done

eject LABEL=cidata || :

short_version=$(sed 's|\.[0-9]*$||' </etc/alpine-release)
new_branch=$(wget -qO- "https://cdn.alpinelinux.org/latest-stable/releases/$(uname -m)/latest-releases.yaml" | yq -r '.[] | select(.title == "Virtual") | .branch')
apk add --no-cache --upgrade apk-tools 2>>/dev/stdout | logger || :
apk upgrade --no-cache --available 2>>/dev/stdout | logger

if [[ -n "${new_branch}" && "${new_branch}" != "v${short_version}" ]] ; then
  logger "migrating to Alpine ${new_branch}"

  chattr -i /etc/apk/repositories || :
  setup-apkrepos https://dl-cdn.alpinelinux.org/${new_branch}/{main,community} || :
  chattr +i /etc/apk/repositories || :

  apk add --no-cache --upgrade apk-tools 2>>/dev/stdout | logger || :
  apk upgrade --no-cache --available 2>>/dev/stdout | logger
fi

apk del doas linux-lts openssh-server-pam syslinux tiny-cloud-alpine tiny-cloud || :
rm -f /etc/motd

for i in $(grep ':/bin/zsh$' /etc/passwd | cut -d ':' -f1) ; do
  su "$i" -c 'source ~/.zshrc && echo | omz update' >>/dev/null 2>>/dev/stdout | logger || :
done

sync_all
for i in $(grep -E '^/dev' </proc/mounts | awk '{print $2}') ; do
  [ $(date +%u) = 2 ] && logger 'running fstrim' && fstrim -v "$i" 2>>/dev/stdout | logger || :
done

onidle.py 2>>/dev/stdout | logger || :

if [ -d "/lib/modules/$(uname -r)" ]; then
  logger 'kernel is the same'
  for i in "${APKS[@]}" ; do
    apks_changed "$i" && rc-service --ifstarted "${services[$i]}" restart 2>>/dev/stdout | logger || :
  done
else
  kernel_apk=$(installed_apks 'linux-virt' | head -n1)
  logger "current kernel is $(uname -r), received a new kernel ${kernel_apk}, rebooting"
  reboot
fi
