"""Send only the foreground store window to the Quickintosh Dock."""
import json
import os
import re
import subprocess
import sys


def store_address(client, pid):
    address = client.get('address', '')
    if (client.get('pid') == pid and client.get('class') == 'io.github.kolunmi.Bazaar'
            and isinstance(address, str) and re.fullmatch('0x[0-9a-fA-F]+', address)):
        return address


if __name__ == '__main__':
    client = json.loads(subprocess.check_output(['hyprctl', '-j', 'activewindow'], timeout=3))
    address = store_address(client, int(sys.argv[1]))
    if address:
        if sys.argv[2:] == ['zoom']:
            script = ('if hl._quickintoshWM then hl._quickintoshWM.zoom("' + address + '",false) '
                      'else hl.dispatch(hl.dsp.window.fullscreen({mode="maximized",action="toggle",window="address:' + address + '"})) end')
            subprocess.run(['hyprctl', 'eval', script], check=True, timeout=5)
            sys.exit()
        cli = os.environ.get('QUICKINTOSH_CLI') or 'quickintosh'
        subprocess.run([cli, 'ipc', 'call', 'windowManager', 'minimize', address], check=True, timeout=5)
