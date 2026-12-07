#!/usr/bin/env bash

set -xeuo pipefail

swapoff -a || :

low_mem='0'
read -r swap_total mem_free < <(free -m | awk '/^Swap:/{s=$2} /^Mem:/{m=$4} END{print s, m}')
if [ "${swap_total}" -eq '0' ] && [ "${mem_free}" -lt '1300' ] ; then
  low_mem='1'
  apk del tmux || :
fi

maybe_install_oh_my_zsh() {
  which zsh && {
    sh <(wget -O- 'https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh')
    git clone --depth=1 https://github.com/zsh-users/zsh-syntax-highlighting ~/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting
    git clone --depth=1 https://github.com/popstas/zsh-command-time ~/.oh-my-zsh/custom/plugins/command-time
  }
}

install_rust_crate() {
  bin="$1"
  git="$2"
  version="$3"
  echo "installing ${bin}"
  if [ "${low_mem}" -eq '1' ] ; then
    cargo install --jobs 1 --force --locked --rev "${version}" --git "${git}"
  else
    cargo install --force --locked --rev "${version}" --git "${git}"
  fi
  mkdir -p /tmp/bin
  mv ~/.cargo/bin/${bin} /tmp/bin/
}

for i in "${ENABLE_FIREWALL}" "${WAN_IS_UP}" "${MAYBE_SET_APK_REPOS}" "${FIND_FIRST_DISK}" "${SYNC_ALL}" ; do
  eval "$i"
done

script_dir=$(realpath "$(dirname "$0")")
cd "${script_dir}"

echo 'disable sshd'
rc-service --ifstarted sshd stop 2>>/dev/null || :
apk del openssh 2>>/dev/null || :
echo -n >/etc/init.d/openssh || :
chattr +i /etc/init.d/openssh || :

echo 'disabling tiny-cloud'
eject LABEL=cidata || :
tiny-cloud --disable || :
apk del tiny-cloud-alpine tiny-cloud || :
deluser --remove-home alpine || :
deluser --remove-home rust || :

umount -l /mnt/{dev,sys,proc} || :
umount -l /mnt || :

if git diff --quiet -- 02-config.sh ; then
  short_version=$(cat /etc/alpine-release | sed 's|\.[0-9]*$||')
  sed --in-place "s|^\\(export ALPINE_SHORT_VERSION=\\).*$|\1'${short_version}'|" 02-config.sh

  apk add --update --no-cache util-linux || :
  sed --in-place "s|^\\(export TARGET_DISK=\\).*$|\1'$(find_first_disk)'|" 02-config.sh
  if [ "${low_mem}" -eq '1' ] ; then
    apk del util-linux
  fi

  vim 02-config.sh
fi

source 02-config.sh

[ -z "${TARGET_DISK}" ] && {
  echo 'TARGET_DISK is not set'
  exit 1
}

[ -d alpine-root ] && {
  [ "${RANDOM_MAC}" = '1' ] && {
    sed --in-place '/^\s*exit$/d' alpine-root/etc/network/if-pre-up.d/random-mac.sh || :
  }
  cp -f alpine-root/etc/network/if-pre-up.d/random-mac.sh /etc/network/if-pre-up.d/ || :
  cp -f alpine-root/etc/network/ifupdown-ng.conf /etc/network/ || :
}

if ! wan_is_up ; then
  setup-dns 9.9.9.9 1.1.1.2 || :
  setup-interfaces || :
  rc-service networking start || :
fi

chattr +i /etc/resolv.conf || :

maybe_set_apk_repos
apk add --update --no-cache nftables || :
enable_firewall

if [ "${low_mem}" -eq '1' ] ; then
  apk del git gnupg nftables vim yq || :
fi

export CXXFLAGS="${CFLAGS}"
export FCFLAGS="${CFLAGS}"
export FFLAGS="${CFLAGS}"

echo "${ANSWERS}" >.answers.conf
echo "USEROPTS='none'" >>.answers.conf
echo "APKREPOSOPTS='$(cat /etc/apk/repositories)'" >>.answers.conf
echo "INTERFACESOPTS='$(cat /etc/network/interfaces)'" >>.answers.conf

mount | grep -q "${TARGET_DISK}" && {
  echo 'target disk is mounted, fixing it'
  disk_file=$(basename "${TARGET_DISK}")
  cp -a /.modloop /root/
  cp -a /media/"${disk_file}"*/apks /root/
  umount /.modloop /media/${disk_file}*
  ln -sf /root/.modloop/modules /lib/modules
  for i in /media/"${disk_file}"*/ ; do
    cp -a /root/apks "$i"
  done
}

mount | grep -q "${TARGET_DISK}" && {
  echo "${TARGET_DISK} is still mounted?"
  exit 1
}

root_partition="${TARGET_DISK}1"
[ "${FORMAT_DISK}" = '1' ] && {
  echo 'creating partition table and filesystem'
  apk add --update --no-cache e2fsprogs sfdisk ||:

  for i in "${TARGET_DISK}"?* ; do
    dd if=/dev/zero of=${i} bs=4K count=1K || :
  done
  dd if=/dev/zero of=${TARGET_DISK} bs=4K count=1 || :
  sync_all

  echo 'type=83' | sfdisk "${TARGET_DISK}"
  sync_all
  sleep 5s

  [ ! -e "${root_partition}" ] && {
    disk=$(sed 's|/dev/||' <<<"${TARGET_DISK}")
    partition=$(sed 's|/dev/||' <<<"${root_partition}")
    dev="/sys/block/${disk}/${partition}/dev"
    IFS=: read -r major minor <"${dev}"
    mknod -m 660 "${root_partition}" b "${major}" "${minor}"
    chown root:disk "${root_partition}"
  }

  mkfs.ext4 -F -O "${MKFS_OPTS}" "${root_partition}"
  fdisk -l
  sync_all
}

# TODO: another disk
# parted /dev/sdb
# mklabel gpt
# mkpart primary ext4 0% 100%
# quit

mount -t ext4 -o "${MOUNT_OPTS}" "${root_partition}" /mnt

SWAP_FILE='/mnt/swapfile'
if [ "${low_mem}" -eq '1' ] ; then
  echo 'too little memory, enabling swap'
  fallocate -l 800M "${SWAP_FILE}" || :
  chmod 00600 "${SWAP_FILE}"
  mkswap "${SWAP_FILE}"
  swapon "${SWAP_FILE}"
  mount -o remount,size=800M /
fi

setup-alpine -e -f .answers.conf

mount --rbind /dev /mnt/dev
mount --rbind /sys /mnt/sys
mount --rbind /proc /mnt/proc

for i in $(sed 's|\s|\n|g' <<<"${PACKAGES}") ; do
  apk add --update --no-cache "$i"
done

[ -d alpine-root ] && rsync --archive --no-perms --no-group --no-owner --chmod=go-w alpine-root/ /mnt/
[ "${low_mem}" -eq '1' ] && apk del rsync || :

sed --in-place "s|^default_kernel_opts=\"quiet \(.*\)\"$|default_kernel_opts=\"\1 ${KERNEL_OPTS}\"|g;s|^default=.*\$|default=virt|" /mnt/etc/update-extlinux.conf # affects grub as well
sed --in-place "s|^#Port 22|Port ${SSH_PORT}|;s|^#PasswordAuthentication yes|PasswordAuthentication no|;s|^AllowTcpForwarding no|AllowTcpForwarding yes|" /mnt/etc/ssh/sshd_config
[ "${SSH_ALLOW_TCP}" = '0' ] && sed --in-place 's|^#ListenAddress 0\.0\.0\.0|ListenAddress 127.0.0.1|;s|^#ListenAddress ::|ListenAddress ::1|' /mnt/etc/ssh/sshd_config
sed --in-place "s|\s*ext4\s*rw,relatime\s*|\text4\t${MOUNT_OPTS} |" /mnt/etc/fstab || :

echo "entering chroot"
chroot /mnt /bin/bash -s <<END
#!/usr/bin/env bash

set -xeuo pipefail

$(declare -f sync_all)

mkdir -p /coredumps
chmod 00440 /etc/sudoers
chmod 00640 /etc/ssh/sshd_config
chmod 00700 /coredumps
chown root:wheel /etc/ssh/sshd_config

source /etc/profile.d/99local.sh 2>>/dev/null || :

echo "installing packages"
apk del doas linux-lts openssh-server-pam syslinux || :
apk add alpine-sdk bash etckeeper git grep grub grub-bios libcap linux-virt musl-dev procps python3 shadow ${WORLD_PACKAGES[*]}
rm -rf /var/cache/apk/*

#update-extlinux
grub-mkconfig
grub-install ${TARGET_DISK}

rc-update del networking boot || :
rc-update del sshd default || :

for i in ${ADD_TO_BOOT_RUNLEVEL[@]} ; do
  [[ "\$i" = net.* ]] && ln -s net.lo "/etc/init.d/\$i" || :
  rc-update add "\$i" boot || :
done

for i in ${ADD_TO_DEFAULT_RUNLEVEL[@]} ; do
  [[ "\$i" = net.* ]] && ln -s net.lo "/etc/init.d/\$i" || :
  rc-update add "\$i" default || :
done

which vim && ln -sf /usr/bin/vim /usr/local/bin/vi

touch \${LOCAL_BANLIST} \${DNS_BANLIST} \${SSH_ALLOWLIST}
for i in ${SSH_ALLOWED_IPS[@]} ; do
  echo "\$i" >>\${SSH_ALLOWLIST}
done

echo "setting up users"
chmod 00700 /root
setup-user -a -g abuild,audio,video,netdev -k "${USER_SSH_KEY}" -f "${USERNAME}" "${USERNAME}"
[ "${ENABLE_PASSWORDLESS_TTY_ROOT_LOGIN}" = 0 ] && usermod -p '*' root
usermod -p '*' "${USERNAME}"

echo "setting podman stuff"
for i in /etc/sub{u,g}id ; do
  echo "${USERNAME}:100000:65536" >"\$i"
done

echo "changing shells"
chsh --shell "${ROOT_SHELL}" root
chsh --shell "${ROOT_SHELL}" "${USERNAME}"

echo "setting up home dir"
mkdir -p /home/USERNAME_WILL_BE_AUTOMATICALLY_REPLACED
mv -f /home/USERNAME_WILL_BE_AUTOMATICALLY_REPLACED/{*,.*} "/home/${USERNAME}/"
[ ! -e /home/${USERNAME}/.bash_alias ] && [ -e /root/.bash_alias ] && cp -v /root/.bash_alias /home/${USERNAME}/.bash_alias
rm -rf /home/USERNAME_WILL_BE_AUTOMATICALLY_REPLACED
chmod 00700 "/home/${USERNAME}"
chown -R "${USERNAME}:${USERNAME}" "/home/${USERNAME}"
mv /etc/crontabs/{USERNAME_WILL_BE_AUTOMATICALLY_REPLACED,${USERNAME}}
chown ${USERNAME}:${USERNAME} /etc/crontabs/${USERNAME}

echo 'installing oh-my-zsh'
su - root -c '$(declare -f maybe_install_oh_my_zsh) ; maybe_install_oh_my_zsh'
su - "${USERNAME}" -c '$(declare -f maybe_install_oh_my_zsh) ; maybe_install_oh_my_zsh'
[ -e /root/.zshrc.pre-oh-my-zsh ] && mv -fv /root/.zshrc{.pre-oh-my-zsh,}
[ -e /home/${USERNAME}/.zshrc.pre-oh-my-zsh ] && mv -fv /home/${USERNAME}/.zshrc{.pre-oh-my-zsh,}

echo 'update mount points'
mkdir -p -m 00000 /root/tmp /home/${USERNAME}/tmp
echo 'tmpfs /root/tmp tmpfs nosuid,nodev,mode=1700,uid=0,gid=0,size=4M 0 0' >>/etc/fstab
echo 'tmpfs /home/${USERNAME}/tmp tmpfs nosuid,nodev,mode=1700,uid=1000,gid=1000,size=4M 0 0' >>/etc/fstab
echo 'proc /proc proc defaults,hidepid=invisible 0 0' >>/etc/fstab
echo '/swapfile none swap defaults 0 0' >>/etc/fstab

[ -e /usr/sbin/unbound ] && {
  mkdir -m 00700 -p /etc/unbound/var
  chown unbound:root /etc/unbound/var
  sudo -u unbound unbound-anchor -v -a /etc/unbound/var/root.key || :
}

[ -e /usr/sbin/nginx ] && {
  touch /var/lib/nginx/logs/{access,error}.log
  chown nginx:nginx /var/lib/nginx/logs/{access,error}.log
  mkdir -m 00500 -p /etc/nginx/ssl -p /etc/nginx/ssl/selfsigned
  wget -qO /etc/nginx/ssl/dh2048.pem https://ssl-config.mozilla.org/ffdhe2048.txt
  echo '2ef7758563185ad0dc1dbc38ab3a91647701e3ebee344fcf86b52e643bacb721  /etc/nginx/ssl/dh2048.pem' | sha256sum -c

  openssl genpkey -algorithm ed25519 -out /etc/nginx/ssl/selfsigned/example.com.key
  openssl req -x509 -nodes -days 36500 \
    -key /etc/nginx/ssl/selfsigned/example.com.key \
    -out /etc/nginx/ssl/selfsigned/example.com.crt \
    -subj "/C=US/ST=State/L=City/O=Organization/OU=Unit/CN=example.com"

  chmod 00400 /etc/nginx/ssl/dh2048.pem /etc/nginx/ssl/selfsigned/*
  chown -R nginx:nginx /etc/nginx/ssl /etc/nginx/ssl/selfsigned

  which certbot && {
    echo 'setting up certbot'

    setup-user -f certbot certbot
    chmod 00700 /home/certbot
    chown -R certbot:certbot /home/certbot

    mkdir -m 00750 -p /var/www/certbot/.well-known/acme-challenge
    chown certbot:nginx /var/www/certbot/.well-known/acme-challenge

    /etc/init.d/nginx checkconfig
  }
}

[ -e /etc/i2pd ] && {
  chown i2pd:i2pd /var/lib/i2pd || :
  chmod go-rx /var/lib/i2pd || :
}

echo 'setting up etckeeper'
git config --global user.name "root"
git config --global user.email "root@${VPS_HOSTNAME}"

rm -fv /etc/ssh/ssh_host_*

cd /etc
rm -f motd || :
etckeeper init || :
etckeeper commit Initial || :
cd /

setup-apkrepos https://dl-cdn.alpinelinux.org/\$(sed 's|\\.[0-9]*$||' </etc/alpine-release)/{main,community} || :
chattr +i /etc/apk/repositories || :

apk add --no-cache --upgrade apk-tools 2>>/dev/stdout || :
apk upgrade --no-cache --available 2>>/dev/stdout || :
apk del doas linux-lts openssh-server-pam syslinux tiny-cloud-alpine tiny-cloud || :
rm -f /etc/motd
etckeeper commit Upgrade || :

echo 'nameserver 127.0.0.1' >/etc/resolv.conf || :
for i in /etc/{conf.d/{coredns,local,nginx},resolv.conf,default/grub,update-extlinux.conf} /root/.config/htop/htoprc ; do
  chattr +i "\$i" || :
done

sync_all
cat /etc/alpine-release || :
END

echo 'installing rust apps'
apk add --update --no-cache gcc musl-dev rustup
rust_home='/mnt/rust'
adduser -D -h "${rust_home}" rust || :
su rust -c "
  rustup-init -y --profile minimal --default-toolchain '${RUST_VERSION}' --target '$(uname -m)-unknown-linux-musl' && source ~/.cargo/env || :
  rustc --print target-cpus | grep native | sed 's|.* (currently ||;s|)\\.||' >/tmp/target-cpu
  export CARGO_TARGET_DIR='${rust_home}'
  $(declare -f install_rust_crate)
  install_rust_crate 'quicssh-rs' 'https://github.com/aruz/quicssh-rs' '${QUICSSH_VERSION}'"

mv /tmp/bin/* /mnt/usr/local/bin/
mv /tmp/target-cpu /mnt/etc/
chown root:root /mnt/{etc/target-cpu,usr/local/bin/*}
rm -rf /mnt/rust

sync_all
if [ "${low_mem}" -eq '1' ] ; then
  apk del gcc musl-dev rustup || :
  rm -rf /var/cache/apks || :
fi
swapoff -a || :

sync_all
umount -l /mnt/{dev,sys,proc} || :
umount -l /mnt || :

sync_all

echo 'INSTALLATION SUCCESS! You can reboot now.'

[ "${REBOOT_AFTER_SUCCESS}" = '1' ] && reboot || :
