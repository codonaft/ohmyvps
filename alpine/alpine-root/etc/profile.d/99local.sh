nft_list() {
  local start="$1" end="$2" first

  IFS= read -r first && [ -n "${first}" ] || return 0

  {
    echo "${start} {${first}"
    cat
  } | {
    paste -sd ',' | tr -d '\n'
    echo "} ${end}"
  } | nft -f -
}

filter_no_comment() {
  grep -v '^\s*#'
}

filter_ipv4() {
  filter_no_comment | grepcidr -e '0.0.0.0/0'
}

filter_ipv6() {
  filter_no_comment | grepcidr -e '::/0'
}

sync_all() {
  sync
  echo 3 >/proc/sys/vm/drop_caches
}

export RUSTFLAGS='-C target-cpu=native -C force-frame-pointers=y -C target-feature=-rdrand -C debuginfo=2'
export CFLAGS='-O3 -pipe -march=native -mno-rdrnd -fPIE -fPIC -fstack-protector-all -fstack-clash-protection --param ssp-buffer-size=4 -Wstack-protector -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2 -fdiagnostics-color=always -ggdb3'
export CXXFLAGS='-O3 -pipe -march=native -mno-rdrnd -fPIE -fPIC -fstack-protector-all -fstack-clash-protection --param ssp-buffer-size=4 -Wstack-protector -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2 -fdiagnostics-color=always -ggdb3'
export FCFLAGS='-O3 -pipe -march=native -mno-rdrnd -fPIE -fPIC -fstack-protector-all -fstack-clash-protection --param ssp-buffer-size=4 -Wstack-protector -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2 -fdiagnostics-color=always -ggdb3'
export FFLAGS='-O3 -pipe -march=native -mno-rdrnd -fPIE -fPIC -fstack-protector-all -fstack-clash-protection --param ssp-buffer-size=4 -Wstack-protector -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2 -fdiagnostics-color=always -ggdb3'
export LDFLAGS='-Wl,-z,now -Wl,-z,relro'

export SYSLOG='/tmp/messages'

export EDITOR='vim'

export WHEEL_UID='1000'
export ADMIN_GROUP='wheel'

export LOCAL_BANLIST='/var/tmp/local-banlist.txt'
export DNS_BANLIST='/var/tmp/dns-banlist.txt'
export SSH_ALLOWLIST='/etc/ssh/allowlist.txt'

export SSH_PORT=$( ( grep -E '^Port\s*[0-9]*$' /etc/ssh/sshd_config || echo 'Port 22' ) | awk '{print $2}' | head -n1 )

export WAN_IFACE=$( ( grep -E '^iface [ew]' /etc/network/interfaces | awk '{print $2}' || ip link show up | grep -E '^[0-9]*: [ew].* state UP' | awk '{print $2}' | sed 's|:||' ) | head -n1)
export WAN_IPV4=$( ( grep -A 3 -E '^iface [ew]' /etc/network/interfaces | grep address | awk '{print $2}' || ip -4 address show up | grep -A 1 -E ': [ew].* state UP ' | grep '\sinet\s' | awk '{print $2}' | sed 's|/.*||' ) | filter_ipv4 | sed 's|/.*||' | head -n1)
export WAN_IPV6_GW=$( ( grep '^\s*gateway' /etc/network/interfaces | awk '{print $2}' || ip -6 route | grep '^default via ' | awk '{print $3}' ) | filter_ipv6 | sed 's|/.*||' | head -n1)

export TOR_SOCKS5_PORT=$(grep '^\s*SocksPort\s*' /etc/tor/torrc | filter_ipv4 | grep -oE ':[0-9]*(\s|$)' | sed 's|:||;s|\s*||g' | head -n1)
export TOR_ONION_DNS_UDP_PORT=$(grep '^\s*DNSPort' /etc/tor/torrc | filter_ipv4 | grep -oE ':[0-9]*(\s|$)' | sed 's|:||;s|\s*||g' | head -n1)

export EXTERNAL_TOR_DNS_HOST='dns4torpnlfs2ifuz2s2yf3fc7rdmsbhm6rw75euj35pac6ap25zgqad.onion'
export EXTERNAL_TOR_DNS="${EXTERNAL_TOR_DNS_HOST}:53"
export EXTERNAL_TOR_DNS_LOCAL_TCP_PORT='5350'

export UNBOUND_DNS_PORT=$(grep -o '^\s*interface:.*@[0-9]*' /etc/unbound/unbound.conf | sed 's|.*@||;s|\s*||g' | head -n1)

export NGINX_CLOUDFLARE_CONF='/etc/nginx/cloudflare.conf'
export NGINX_ALLOWLIST_CONF='/etc/nginx/allowlist.conf'
