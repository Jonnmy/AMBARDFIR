#!/usr/bin/env bash
# AMBARDFIR Linux - prueba REAL de CTRL+C durante una adquisicion, con un terminal (pty).
# El terminal lo crea "script" (util-linux) o, si no existe, el modulo pty de python3. El CTRL+C es
# el caracter 0x03 escrito en el terminal, que el kernel convierte en SIGINT, como al pulsar la tecla.
# La "herramienta" es un sh con SIGINT restablecido a su accion por defecto (un proceso en segundo
# plano de bash lo hereda ignorado), como dc3dd o ewfacquire, que instalan su propio manejador:
# sin el aislamiento del framework, CTRL+C la mataria. Lanza un nieto (sleep).
# SIGINT se restablece con "env --default-signal=INT" (coreutils 8.31+) o, en coreutils antiguo,
# con "timeout --foreground", que instala su manejador y el hijo lo recibe por defecto.
# No toca discos ni evidencia.
# Uso: bash Linux/Pruebas/test_interrupcion.sh      Salida: 0 si todo pasa, 3 si no aplica.
R="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
f=''; for t in mkfifo stty; do command -v "$t" >/dev/null 2>&1 || f="$f $t"; done
if env --default-signal=INT true >/dev/null 2>&1; then export AMB_HERR=env
elif timeout --foreground 1 true >/dev/null 2>&1; then export AMB_HERR=timeout
else f="$f env--default-signal(o timeout--foreground)"; fi
if [ -n "${AMB_PRUEBA_PTY:-}" ]; then PTY="$AMB_PRUEBA_PTY"
elif command -v script >/dev/null 2>&1; then PTY=script
elif command -v python3 >/dev/null 2>&1; then PTY=python3
else f="$f script(o python3)"; fi
[ -n "$f" ] && { printf '[NO APLICA] Faltan:%s\n' "$f"; exit 3; }
# en_pty <orden>: ejecuta la orden en un terminal nuevo; la entrada y la salida pasan por el.
# "stty sane": util-linux antiguo (2.23) copia los ajustes de su entrada, que aqui no es un
# terminal, y el pty quedaria sin ISIG (CTRL+C no generaria SIGINT) ni eco.
en_pty() {
    if [ "$PTY" = script ]; then script -q -c "stty sane; $1" /dev/null
    else python3 -c 'import pty, sys; pty.spawn(["sh", "-c", sys.argv[1]])' "stty sane; $1"; fi
}
printf '(terminal: %s; SIGINT de la herramienta restablecido con: %s)\n' "$PTY" "$AMB_HERR"
# Un SIGINT ignorado al arrancar (p. ej. lanzada con '&') se hereda y no se puede capturar:
# la prueba no seria valida.
if [ $(( 0x$(sed -n 's/^SigIgn:[[:space:]]*//p' /proc/$$/status) & 2 )) -ne 0 ]; then
    printf '[NO APLICA] Esta shell ignora SIGINT (lanzada en segundo plano): ejecutela en primer plano.\n'; exit 3
fi
pass=0; fail=0

vivo() { [ -n "$1" ] && [ -r "/proc/$1/stat" ] && [ "$(sed 's/.*) //' "/proc/$1/stat" 2>/dev/null | cut -d' ' -f1)" != Z ]; }
esperar() { local i=0 lim=$(( ${2:-20} * 5 )); while [ "$i" -lt "$lim" ]; do grep -qa -- "$1" "$OUT" && return 0; sleep 0.2; i=$((i + 1)); done; return 1; }
contar() { grep -ao -- "$1" "$OUT" | wc -l; }

escenario() { # escenario <nombre> <normal|antiguo> <duracion> <respuestas...>
    local nombre="$1" modo="$2" dur="$3"; shift 3
    local SB e=() p0='' p1='' p2='' n i spid rc=-1 ab=-1 v1=no v2=no v0=no m
    SB="$(mktemp -d "${TMPDIR:-/tmp}/amb_int.XXXXXX")"; OUT="$SB/salida"; mkfifo "$SB/in"
    cat > "$SB/driver.sh" <<'EOD'
export NO_COLOR=1 FORENSIC_LANG=ES LC_ALL=C.UTF-8
AMB_SOURCE_ONLY=1 . "$1/ambardfir.sh"
set +u
SB="$2"; LOG_DIR="$SB/Logs"; mkdir -p "$LOG_DIR"; EVID_DIR=''
[ "$3" = antiguo ] && AMB_SETSID_W=0
if [ "$AMB_HERR" = env ]; then pfx=(env --default-signal=INT); else pfx=(timeout --foreground "$(( $4 + 120 ))"); fi
# pid0: proceso que restablece SIGINT (timeout) o el propio sh (env hace exec).
acquire "Prueba_int" "$AMB_HERR" "-" -- "${pfx[@]}" sh -c 'if [ "$3" = env ]; then echo $$ > "$1/pid0"; else echo "$PPID" > "$1/pid0"; fi; echo $$ > "$1/pid1"; sleep "$2" & echo $! > "$1/pid2"; wait' sh "$SB" "$4" "$AMB_HERR"
echo "FIN RC=$? ABORTADO=$ACQ_ABORTED"
# El terminal sigue abierto hasta que la prueba compruebe los procesos (si se cerrase,
# el SIGHUP del terminal los mataria y ocultaria un grupo mal terminado).
read -r _
EOD
    # "script" va en PRIMER plano: un proceso en segundo plano de bash hereda SIGINT ignorado y
    # el CTRL+C no tendria efecto. Lo que teclea y comprueba (controlar) va en segundo plano.
    controlar "$@" > "$SB/control" 2>&1 &
    spid=$!
    en_pty "bash '$SB/driver.sh' '$R' '$SB' $modo $dur" < "$SB/in" > "$OUT" 2>&1
    wait "$spid" 2>/dev/null
    mapfile -t e < <(grep '^E ' "$SB/control" | cut -c3-)
    m="$(grep -ao 'FIN RC=[0-9]* ABORTADO=[0-9]' "$OUT" | head -n1)"
    if [ -n "$m" ]; then rc="${m#FIN RC=}"; rc="${rc%% *}"; ab="${m##*=}"; fi
    read -r v0 v1 v2 < <(grep '^V ' "$SB/control" | cut -c3-) || true
    p0="$(cat "$SB/pid0" 2>/dev/null)"; p1="$(cat "$SB/pid1" 2>/dev/null)"; p2="$(cat "$SB/pid2" 2>/dev/null)"
    finalizar "$@"
}

controlar() { # se ejecuta en segundo plano; escribe "E <error>" y "V <timeout> <herramienta> <nieto>"
    local p0 p1 p2 n i=0 m r v0=no v1=no v2=no
    exec 3> "$SB/in"
    esperar 'CTRL+C no interrumpe' || echo "E no arranco acquire"
    for i in $(seq 50); do [ -s "$SB/pid2" ] && break; sleep 0.1; done
    p0="$(cat "$SB/pid0" 2>/dev/null)"; p1="$(cat "$SB/pid1" 2>/dev/null)"; p2="$(cat "$SB/pid2" 2>/dev/null)"
    [ -n "$p2" ] || echo "E la herramienta no escribio sus PID"
    i=0
    for r in "$@"; do
        i=$((i + 1)); n="$(contar 'Abortar')"
        printf '\003' >&3                                   # CTRL+C desde el terminal
        m=0; while [ "$m" -lt 50 ] && [ "$(contar 'Abortar')" -le "$n" ]; do sleep 0.2; m=$((m + 1)); done
        [ "$(contar 'Abortar')" -gt "$n" ] || { echo "E CTRL+C $i no pidio confirmacion"; break; }
        { vivo "$p1" && vivo "$p2"; } || echo "E la herramienta murio al pulsar CTRL+C $i (antes de confirmar)"
        # NN: antes de contestar N se pulsa CTRL+C otra vez, con la pregunta abierta.
        m="$(contar 'Abortar')"
        if [ "$r" = NN ]; then sleep 0.5; printf '\003' >&3; sleep 0.5; fi
        printf '%s\r' "${r:0:1}" >&3
        if [ "$r" != S ]; then
            esperar 'Se contin' 10 || echo "E no informo de que continua"
            sleep 0.5
            [ "$(contar 'Abortar')" -eq "$m" ] || echo "E volvio a preguntar por un CTRL+C ya contestado"
            { vivo "$p1" && vivo "$p2"; } || echo "E la herramienta no siguio tras responder N"
        fi
    done
    esperar 'FIN RC=' $((dur + 30)) || echo "E el driver no termino"
    sleep 0.5
    # Estado de los procesos con el terminal AUN abierto.
    vivo "$p0" && v0=si; vivo "$p1" && v1=si; vivo "$p2" && v2=si
    echo "V $v0 $v1 $v2"
    printf '\r' >&3; exec 3>&-
}

finalizar() {
    local i J="$SB/Logs/Forensic_Journal_Global.log" C="$SB/Logs/Forensic_Commands.log"
    [ -f "$J" ] || e+=("no hay diario")
    if [ "${*: -1}" = S ]; then
        [ "$rc" = 2 ] && [ "$ab" = 1 ] || e+=("esperado rc=2 abortado=1, obtenido rc=$rc abortado=$ab")
        [ "$v0$v1$v2" = nonono ] || e+=("quedan procesos vivos del grupo (timeout=$v0 herramienta=$v1 nieto=$v2)")
        grep -q '\[ABORTADO\]' "$J" 2>/dev/null || e+=("el diario no registra ABORTADO")
        grep -q 'codigo      : 2' "$C" 2>/dev/null || e+=("el registro de comandos no tiene codigo 2")
    else
        [ "$rc" = 0 ] && [ "$ab" = 0 ] || e+=("esperado rc=0 abortado=0, obtenido rc=$rc abortado=$ab")
        grep -q '\[Prueba_int\] \[EXITO\]' "$J" 2>/dev/null || e+=("el diario no registra EXITO")
    fi
    for i in "$p2" "$p1" "$p0"; do vivo "$i" && kill -KILL "$i" 2>/dev/null; done
    if [ "${#e[@]}" -eq 0 ]; then
        pass=$((pass + 1)); printf '[PASA] %s\n' "$nombre"
    else
        fail=$((fail + 1)); printf '[FALLA] %s\n' "$nombre"
        for i in "${e[@]}"; do printf '        %s\n' "$i"; done
        printf '        salida: %s\n' "$(tr -d '\r' < "$OUT" | tail -c 500 | tr '\n' '|')"
    fi
    rm -rf -- "$SB"
}

escenario 'I-01 CTRL+C + N: la herramienta sigue y acaba con su codigo real (modo detectado: setsid -w si existe)' normal 4 N
escenario 'I-02 CTRL+C + N, CTRL+C + S: aborta, mata el grupo (hijo y nieto), rc=2, ABORTADO (modo detectado)' normal 300 N S
escenario 'I-03 CTRL+C + N: sigue y acaba (modo util-linux antiguo, set -m)' antiguo 4 N
escenario 'I-04 CTRL+C + S: aborta y mata el grupo (modo util-linux antiguo, set -m)' antiguo 300 S
escenario 'I-05 CTRL+C, otro CTRL+C con la pregunta abierta y N: no vuelve a preguntar y acaba con su codigo real' normal 6 NN
printf '\nResultado: %s pasan, %s fallan\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
