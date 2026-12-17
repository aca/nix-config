# Words are passed to fish as $argv, so no quoting is needed on the elvish
# side. Fish escapes each word to rebuild the command line; the last word
# (the one being completed) is left empty instead of becoming ''.
# Output is reshaped in fish, since per-item work in elvish is the bottleneck:
#   line 0:      N, the number of candidates without description
#   next N:      those candidates (emitted as plain strings, no per-item call)
#   rest:        pairs of lines: stem, "stem | desc"
# Order doesn't matter, elvish sorts candidates by stem.
var script = '
set -l w (string escape -- $argv)
test -z "$argv[-1]"; and set w[-1] ""
set -l c (complete --do-complete=(string join " " -- $w))
set -l d (string match -- "*"\t"*" $c)
math (count $c) - (count $d)
string match -v -- "*"\t"*" $c
string replace -r -- ''^([^\t]*)\t(.*)$'' ''$1\n$1 | $2'' $d
true # string match/replace exit 1 when nothing matches
'

fn fish-conv-cand {|@words|
  var l = [(fish -c $script -- $@words | from-lines)]
  var n = (+ 1 $l[0])
  all $l[1..$n]
  range &step=2 $n (count $l) | each { |i|
    edit:complex-candidate $l[$i] &display=$l[(+ $i 1)]
  }
}

# ls /home/rok/src/github.com/fish-shell/fish-shell/share/completions | sed 's/\.fish$//'
var commands = [
    7z
    adb
    age
    age-keygen
    alsactl
    alsamixer
    ansible
    ansible-galaxy
    ansible-playbook
    apack
    ar
    argparse
    as
    at
    aunpack
    aura
    awk
    aws
    az
    badblocks
    base64
    basename
    bb-wrapper
    bc
    bg
    bind
    bluetoothctl
    bootctl
    brew
    btrfs
    cabal-dev
    cabal
    caddy
    caffeinate
    cargo
    cf
    chgrp
    chmod
    choice
    choose
    chown
    clang++
    clang
    clj
    clojure
    configure
    conjure
    convert
    coredumpctl
    cpupower
    cryptsetup
    csc
    csharp
    csh
    csi
    curl
    cut
    dart
    date
    dconf
    dd
    df
    dhclient
    dhcpcd
    dig
    direnv
    diskutil
    disown
    display
    dmesg
    docker
    du
    efibootmgr
    efivar
    elvish
    emacs
    entr
    ethtool
    expect
    feh
    ffmpeg
    ffplay
    ffprobe
    fg

    fzf

    gcc
    gdb
    gdbus

    gh

    git
    gitk

    godoc
    go
    gofmt
    goimports

    homectl
    hostnamectl

    htop
    hwinfo

    iconv

    ifconfig
    ifdata
    ifdown
    if
    ifup
    ip
    ipset
    iptables
    isatty

    journalctl
    jq

    killall
    kill

    kubectl
    launchctl
    less

    ln
    localectl
    locate
    loginctl

    lpq
    lpr
    lprm
    lpstat
    lsblk
    lscpu

    ls
    lsof
    lsusb
    lua

    machinectl
    make
    man

    mix
    mkbundle
    mkdir
    mkdocs
    mkdosfs
    mkfs.fat
    mkfs.vfat
    mkinitcpio
    mkpasswd
    mktemp
    mkvextract
    mocha
    mocp
    modinfo
    modprobe
    mogrify
    monodis
    mono
    monop
    montage
    mosh
    mount

    mpv
    msfconsole
    msfdb
    msfvenom
    msgfmt
    mtr

    ncat
    ncdu
    nc
    netcat
    networkctl

    nmap
    nmcli
    nm
    node
    npm

    nvim

    pkill

    ps
    psql

    rclone

    resolvectl
    return
    rfkill
    rgrep
    rmdir
    rm
    rmmod
    root
    roswell

    rsync

    rustc
    rustup
    s3cmd
    sad
    sass-convert
    sass
    sbcl
    sbt
    scanimage
    schtasks
    scons
    scp
    screen
    scrot
    scrypt
    scss
    sed
    seq
    serve
    service
    set_color
    setfacl
    set
    setsid
    setx
    setxkbmap
    sfdx
    sftp
    sha1sum
    sha224sum
    sha256sum
    sha384sum
    sha512sum
    shortcuts
    signify
    snap
    sops
    sort
    source
    spago
    speedtest-cli
    speedtest
    sphinx-apidoc
    sphinx-autogen
    sphinx-build
    sphinx-quickstart
    sqlsharp
    src
    ssh-copy-id
    ssh
    sshfs
    stack
    starship
    stat
    status
    stow
    strace
    stream
    string
    subl
    sudo
    su
    sv
    svn
    sylpheed
    synclient
    sysbench
    sysctl
    systemctl
    systemd-analyze
    systemd-cryptenroll
    systemd-nspawn
    tail
    tar
    tcpdump
    tcsh
    tee
    telnet
    termite
    terraform
    test
    tex
    tig
    timedatectl
    time
    timeout
    tmutil
    tmux
    tmuxinator
    tokei
    toot
    top
    topgrade
    totem
    touch
    tox
    tracepath
    traceroute
    transmission-remote
    trap
    trash-empty
    trash
    trash-list
    trash-put
    trash-restore
    travis
    tree
    tr
    tsc
    tshark
    ttx
    tuned-adm
    type

    udevadm


    vim
    vips
    virsh
    vmctl
    wait
    wajig
    watch
    wc
    xargs

    zig
]

# One fallback completer instead of 300 map entries; arg-completer[''] is
# consulted only for commands without their own completer.
set edit:completion:arg-completer[''] = {|@args|
    if (has-value $commands $args[0]) {
        fish-conv-cand $@args
    } else {
        edit:complete-filename $@args
    }
}
