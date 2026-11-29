#!/usr/bin/env python3
# AMBARDFIR Linux - prueba REAL de CTRL+C durante una adquisicion, con un terminal (pty).
# La senal la genera el terminal, igual que cuando el examinador pulsa CTRL+C.
# No toca discos ni evidencia: la "herramienta" es un sh que lanza un proceso hijo.
# Uso: python3 Linux/Pruebas/test_interrupcion.py      Salida: 0 si todo pasa.
import os, pty, re, select, signal, sys, tempfile, time, shutil

R = os.path.realpath(os.path.join(os.path.dirname(__file__), '..'))
fallos = 0
pasan = 0

DRIVER = r'''
export NO_COLOR=1 FORENSIC_LANG=ES LC_ALL=C.UTF-8
AMB_SOURCE_ONLY=1 . "$1/ambardfir.sh"
set +u
SB="$2"; LOG_DIR="$SB/Logs"; mkdir -p "$LOG_DIR"; EVID_DIR=''
[ "$3" = antiguo ] && AMB_SETSID_W=0
acquire "Prueba_int" "python3" "-" -- python3 -c "$HERR" "$SB" "$4"
echo "FIN RC=$? ABORTADO=$ACQ_ABORTED"
# El terminal sigue abierto hasta que la prueba compruebe los procesos (si se cerrase,
# el SIGHUP del terminal los mataria y ocultaria un grupo mal terminado).
read -r _
'''

# Herramienta simulada: como dc3dd o ewfacquire, REINSTALA su manejador de SIGINT (un proceso
# en segundo plano de bash lo hereda ignorado) y lanza un proceso nieto.
HERR = r'''
import os, signal, subprocess, sys
signal.signal(signal.SIGINT, signal.SIG_DFL)
sb, dur = sys.argv[1], sys.argv[2]
open(sb + "/pid1", "w").write(str(os.getpid()))
p = subprocess.Popen(["sleep", dur])
open(sb + "/pid2", "w").write(str(p.pid))
sys.exit(p.wait())
'''


def vivo(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    try:  # un zombi cuenta como terminado
        with open('/proc/%d/stat' % pid) as f:
            return f.read().split(')')[-1].split()[0] != 'Z'
    except OSError:
        return False


def escenario(nombre, modo, duracion, respuestas):
    """respuestas: lista de 'N'/'S' que se envian tras cada CTRL+C."""
    global fallos, pasan
    sb = tempfile.mkdtemp(prefix='amb_int.')
    drv = os.path.join(sb, 'driver.sh')
    with open(drv, 'w') as f:
        f.write(DRIVER)
    pid, fd = pty.fork()
    if pid == 0:
        os.environ['HERR'] = HERR
        os.execvp('bash', ['bash', drv, R, sb, modo, str(duracion)])
    buf = b''

    def leer_hasta(patron, limite=20):
        nonlocal buf
        fin = time.time() + limite
        while time.time() < fin:
            if re.search(patron, buf):
                return True
            r, _, _ = select.select([fd], [], [], 0.2)
            if r:
                try:
                    d = os.read(fd, 4096)
                except OSError:
                    break
                if not d:
                    break
                buf += d
        return bool(re.search(patron, buf))

    errores = []
    if not leer_hasta(rb'CTRL\+C no interrumpe'):
        errores.append('no arranco acquire')
    p1f, p2f = os.path.join(sb, 'pid1'), os.path.join(sb, 'pid2')
    for _ in range(50):
        if os.path.exists(p2f) and os.path.getsize(p2f) > 0:
            break
        time.sleep(0.1)
    try:
        p1 = int(open(p1f).read()); p2 = int(open(p2f).read())
    except Exception:
        p1 = p2 = -1
        errores.append('la herramienta no escribio sus PID')
    for i, resp in enumerate(respuestas):
        n_antes = buf.count('Abortar'.encode())
        os.write(fd, b'\x03')  # CTRL+C desde el terminal
        fin = time.time() + 10
        while time.time() < fin and buf.count(b'Abortar') <= n_antes:
            leer_hasta(rb'$^', 0.3)
        if buf.count(b'Abortar') <= n_antes:
            errores.append('CTRL+C %d no pidio confirmacion' % (i + 1))
            break
        if p1 > 0 and not (vivo(p1) and vivo(p2)):
            errores.append('la herramienta murio al pulsar CTRL+C %d (antes de confirmar)' % (i + 1))
        os.write(fd, (resp + '\r').encode())
        if resp == 'N':
            if not leer_hasta(rb'Se contin', 10):
                errores.append('no informo de que continua')
            time.sleep(0.5)
            if p1 > 0 and not (vivo(p1) and vivo(p2)):
                errores.append('la herramienta no siguio tras responder N')
    if not leer_hasta(rb'FIN RC=\d+ ABORTADO=\d', duracion + 30):
        errores.append('el driver no termino')
    m = re.search(rb'FIN RC=(\d+) ABORTADO=(\d)', buf)
    rc, ab = (int(m.group(1)), int(m.group(2))) if m else (-1, -1)
    time.sleep(0.5)
    # Estado de los procesos con el terminal AUN abierto.
    vivos = (vivo(p1), vivo(p2)) if p1 > 0 else (False, False)
    os.write(fd, b'\r')
    try:
        os.waitpid(pid, 0)
    except ChildProcessError:
        pass
    os.close(fd)
    time.sleep(0.3)
    journal = ''
    try:
        journal = open(os.path.join(sb, 'Logs', 'Forensic_Journal_Global.log'), encoding='utf-8').read()
        cmds = open(os.path.join(sb, 'Logs', 'Forensic_Commands.log'), encoding='utf-8').read()
    except OSError:
        cmds = ''
        errores.append('no hay diario')
    if respuestas and respuestas[-1] == 'S':
        if rc != 2 or ab != 1:
            errores.append('esperado rc=2 abortado=1, obtenido rc=%d abortado=%d' % (rc, ab))
        if any(vivos):
            errores.append('quedan procesos vivos del grupo (herramienta vivo=%s, nieto vivo=%s)' % vivos)
        if '[ABORTADO]' not in journal:
            errores.append('el diario no registra ABORTADO')
        if 'codigo      : 2' not in cmds:
            errores.append('el registro de comandos no tiene codigo 2')
    else:
        if rc != 0 or ab != 0:
            errores.append('esperado rc=0 abortado=0, obtenido rc=%d abortado=%d' % (rc, ab))
        if '[Prueba_int] [EXITO]' not in journal:
            errores.append('el diario no registra EXITO')
    for p in (p1, p2):
        if p > 0 and vivo(p):
            os.kill(p, signal.SIGKILL)
    shutil.rmtree(sb, ignore_errors=True)
    if errores:
        fallos += 1
        print('[FALLA] %s' % nombre)
        for e in errores:
            print('        %s' % e)
        print('        salida: %s' % buf.decode('utf-8', 'replace').replace('\r', '')[-600:].replace('\n', ' | '))
    else:
        pasan += 1
        print('[PASA] %s' % nombre)


escenario('I-01 CTRL+C + N: la herramienta sigue y acaba con su codigo real (setsid -w)', 'normal', 4, ['N'])
escenario('I-02 CTRL+C + N, CTRL+C + S: aborta, mata el grupo (hijo y nieto), rc=2, ABORTADO (setsid -w)', 'normal', 300, ['N', 'S'])
escenario('I-03 CTRL+C + N: sigue y acaba (modo util-linux antiguo, set -m)', 'antiguo', 4, ['N'])
escenario('I-04 CTRL+C + S: aborta y mata el grupo (modo util-linux antiguo, set -m)', 'antiguo', 300, ['S'])
print('\nResultado: %d pasan, %d fallan' % (pasan, fallos))
sys.exit(1 if fallos else 0)
