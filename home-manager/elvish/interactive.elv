use str
use path
use platform

set edit:command-abbr['ju'] = 'sudo journalctl -u'
set edit:command-abbr['juu'] = 'journalctl --user -u'

set edit:command-abbr['gco'] = 'git checkout'
set edit:command-abbr['gpr'] = 'git pull --rebase'
set edit:command-abbr['grc'] = 'git rebase --continue'

set edit:command-abbr['c'] = 'cd'
set edit:command-abbr['k'] = 'kubectl'
set edit:command-abbr['j'] = 'just'
set edit:command-abbr['g'] = 'git'

set edit:command-abbr['got'] = 'go test -v -run '

set edit:command-abbr['gi'] = 'grep -i'

set edit:command-abbr['os'] = 'openstack '
set edit:command-abbr['ta'] = 'tmux attach -t'
set edit:command-abbr['dr'] = 'deno run -A'
set edit:command-abbr['elv'] = 'elvish'
set edit:command-abbr['mkdir'] = 'mkdir -p'
set edit:command-abbr['dc'] = 'cd'
set edit:command-abbr['cp'] = 'cp -avn'
set edit:command-abbr['ssht'] = 'ssh -t'
set edit:command-abbr['mv'] = 'mv -vn'
set edit:command-abbr['v'] = 'nvim'
set edit:command-abbr['svc'] = 'sudo systemctl'
set edit:command-abbr['svcu'] = 'systemctl --user'
set edit:command-abbr['xargsi'] = 'xargs -I@'
set edit:command-abbr['ea'] = 'each { |x|'


# OSC7
var osc7-host = (platform:hostname)
set edit:before-readline = [
  $@edit:before-readline
  {
    var osc7-uri = (printf "file://%s%s" $osc7-host $pwd)
    printf "\e]7;%s\e\\" $osc7-uri > /dev/tty
    # tmux passthrough OSC 7 removed (remote tmux split feature abandoned)
    # if (has-env TMUX) {
    #   printf "\ePtmux;\e\e]7;%s\a\e\\" $osc7-uri > /dev/tty
    # }
  }
]
