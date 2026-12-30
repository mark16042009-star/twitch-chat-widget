import socket
from pathlib import Path
import ast
root=Path(__file__).resolve().parent
ast.parse((root/'server.py').read_text(encoding='utf-8'))
assert (root/'widget.html').is_file()
with socket.socket() as sock:
    try:
        sock.bind(('127.0.0.1',17896))
    except OSError:
        raise SystemExit('Port 17896 unavailable. No services were stopped.')
print('Sneep installed. Run start.cmd on Windows.')
