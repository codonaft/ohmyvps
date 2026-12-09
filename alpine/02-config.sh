# NOTE: uncomment the next line if you want to cancel:
# exit

export TARGET_DISK=''

export FORMAT_DISK='1' # NOTE: 1 will create dos partition table with a single ext4 partition!
export MKFS_OPTS='fast_commit'

export MOUNT_OPTS='defaults,noatime,nodiratime,discard,commit=60,errors=remount-ro'
export KERNEL_OPTS='random.trust_cpu=off init_on_free=1 init_on_alloc=1 vt.cur_default=0x00790011 usbcore.autosuspend=-1 zswap.enabled=1'

export SSH_PORT='666'
export SSH_ALLOW_TCP='0'
export RANDOM_MAC='0'
export VPS_HOSTNAME='vps'

export ROOT_SHELL='/bin/zsh'
export ENABLE_PASSWORDLESS_TTY_ROOT_LOGIN='0'

export REBOOT_AFTER_SUCCESS='1'

export USERNAME='vpsuser'
export USER_SHELL='/bin/zsh'
export USER_SSH_KEY='https://github.com/username.keys'
#export USER_SSH_KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOIiHcbg/7ytfLFHUNLRgEAubFz/13SwXBOM/05GNZe4 juser@example.com'

# NOTE: perhaps your default IPv6 gateway should be there as well
export SSH_ALLOWED_IPS=(
  #0.0.0.0
  #1.2.3.4
  #5.6.7.0/24
  #2001:db8:3333:4444:5555:6666:7777:8888
)

export WORLD_PACKAGES=(
  bind-tools
  busybox-extras
  #certbot
  colordiff
  coredns
  coreutils
  #conntrack-tools
  curl
  #e2fsprogs-extra
  file
  fio
  #gcompat
  grepcidr3
  gzip
  htop
  #i2pd
  inotify-tools
  iperf3
  iproute2
  #jless
  jq
  logrotate
  macchanger
  mtr
  ncdu
  #netifrc
  nftables
  #nginx-mod-http-brotli
  #nginx
  podman
  #py3-langdetect
  py3-psutil
  rsync
  rtorrent
  sed
  socat
  sudo
  #tinyproxy
  tmux
  tor
  tshark
  unbound
  util-linux
  vim
  #wpa_supplicant
  yq
  zsh
  zsh-vcs
)

export ADD_TO_BOOT_RUNLEVEL=(
  #net.lo
  #net.eth0
  #net.wlan0
  networking
  swap
)

export ADD_TO_DEFAULT_RUNLEVEL=(
  cgroups
  coredns
  local
  ntpd
  quicssh-rs
  sshd
  #tinyproxy
  tor
  #unbound
)

# NOTE: the OS will be upgraded to the recent one after successful installation anyway
# NOTE: if the newest image contains some breaking change, use the older supported version from https://alpinelinux.org/releases
export ALPINE_SHORT_VERSION=''

export RUST_VERSION='1.100.1'
export QUICSSH_VERSION='1fd2c5611f1e7d62ef32111abb19b21bbd8dea79'

export CFLAGS='-O3 -pipe -march=native -mno-rdrnd -fPIE -fPIC -fstack-protector-all -fstack-clash-protection --param ssp-buffer-size=4 -Wstack-protector -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2 -fdiagnostics-color=always'
export LDFLAGS='-Wl,-z,now -Wl,-z,relro'
export RUSTFLAGS='-C target-cpu=native -C force-frame-pointers=y -C target-feature=-rdrand -C debuginfo=2'

# https://github.com/alpinelinux/alpine-conf/blob/master/setup-alpine.in
export ANSWERS="
KEYMAPOPTS='none'

HOSTNAMEOPTS='${VPS_HOSTNAME}'

DEVDOPTS='mdev'

#DNSOPTS='9.9.9.11 149.112.112.11'
DNSOPTS='127.0.0.1'

TIMEZONEOPTS='UTC'

#PROXYOPTS='http://webproxy:8080'
PROXYOPTS='none'

SSHDOPTS='openssh'

NTPOPTS='chrony'

DISKOPTS='-m sys /mnt'"
