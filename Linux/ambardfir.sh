#!/usr/bin/env bash
# =============================================================================
#  AMBARDFIR Linux v3.1 - Framework de adquisicion forense para Linux
#  (c) 2026 Euclides Junior Angeles Alcantara - Licencia MIT (ver LICENSE)
#
#  Version para Linux de Windows/AMBARDFIR.bat: mismos menus, mismo procedimiento y
#  mismas garantias (diario UTC con examinador, registro de comandos con codigo real,
#  inventario SHA-256 de herramientas, sellado encadenado compatible con Windows,
#  proteccion contra sobrescritura, destino separado del origen, testigo de parcial,
#  CTRL+C con confirmacion). Las herramientas son las equivalentes de Linux.
#
#  Requisitos: bash 4+, GNU coreutils y findutils (realpath -m, find -printf, du -b; BusyBox
#  no basta), util-linux (lsblk, findmnt, blockdev, setsid). Cualquier distribucion: no
#  depende de apt, dnf, zypper ni pacman.
# =============================================================================
if [ -z "${BASH_VERSION:-}" ] || [ "${BASH_VERSINFO[0]:-0}" -lt 4 ]; then
    echo "AMBARDFIR necesita bash 4 o posterior. / AMBARDFIR needs bash 4 or later." >&2
    exit 1
fi
set -u
umask 027
export LC_NUMERIC=C

AMB_VERSION="3.1"
AMB_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
AMB_PROJECT="$(dirname -- "$AMB_ROOT")"
AMB_TOOLS="$AMB_ROOT/herramientas"
# Las herramientas del medio del examinador van PRIMERO en el PATH.
export PATH="$AMB_TOOLS/bin:$PATH"

# shellcheck source=lib/comun.sh
. "$AMB_ROOT/lib/comun.sh"
# shellcheck source=lib/sello.sh
. "$AMB_ROOT/lib/sello.sh"
# shellcheck source=lib/adquirir.sh
. "$AMB_ROOT/lib/adquirir.sh"
for _m in "$AMB_ROOT"/modulos/*.sh; do
    # shellcheck source=/dev/null
    . "$_m"
done

: "${EVID_ROOT:=$AMB_PROJECT/Evidencias}"
EVID_DIR=''
LAST_SEAL=''

# ---------------------------------------------------------------------------
# Arranque
# ---------------------------------------------------------------------------
cabecera() {
    printf '%s==========================================================================%s\n' "$C_TITLE" "$C_RESET"
    printf '%s                            A M B A R D F I R%s\n' "$C_TITLE" "$C_RESET"
    printf '%s           %s  v%s - Linux%s\n' "$C_TITLE" "$(T 'Framework de Adquisición Forense' 'Forensic Acquisition Framework')" "$AMB_VERSION" "$C_RESET"
    printf '%s                (c) 2026 Euclides Junior Ángeles Alcántara%s\n' "$C_TITLE" "$C_RESET"
    printf '%s==========================================================================%s\n' "$C_TITLE" "$C_RESET"
}

# Sin "!" en la ruta del framework (igual que Windows) no hace falta aqui; si las rutas
# con caracteres de control: se rechazan porque acabarian en los registros.
comprobar_ruta_framework() {
    local _f
    _f="$(amb_faltan "$AMB_REQ_IMPRESCINDIBLES")"
    if [ -n "$_f" ]; then
        echo "Faltan utilidades imprescindibles: $_f. Instálelas (o lleve versiones estáticas en Linux/herramientas/bin) antes de usar AMBARDFIR: sin ellas el diario, los hashes o los sellos serían incorrectos." >&2
        echo "Missing required utilities: $_f. Install them (or carry static builds in Linux/herramientas/bin) before using AMBARDFIR." >&2
        exit 1
    fi
    # Opciones GNU imprescindibles (BusyBox no las tiene): sin "realpath -m" no se puede
    # comprobar que el destino no esta dentro del origen.
    _f="$(amb_faltan_gnu)"
    if [ -n "$_f" ]; then
        echo "Faltan opciones GNU imprescindibles: $_f. AMBARDFIR necesita GNU coreutils y findutils (BusyBox no basta)." >&2
        echo "Missing required GNU options: $_f. AMBARDFIR needs GNU coreutils and findutils (BusyBox is not enough)." >&2
        exit 1
    fi
    if printf '%s' "$AMB_ROOT" | LC_ALL=C grep -q '[[:cntrl:]]'; then
        echo "La ruta del framework contiene caracteres de control. / Framework path has control characters." >&2
        exit 1
    fi
}

comprobar_root() {
    if [ "$(id -u)" -ne 0 ]; then
        msg_warn "Sin privilegios de root: RAM, discos, bloqueo de escritura y triaje no estarán disponibles." "Without root privileges: RAM, disks, write blocking and triage will not be available."
        if command -v sudo >/dev/null 2>&1 && [ -z "${AMB_NO_SUDO:-}" ] && [ -t 0 ]; then
            if confirmar "¿Relanzar con sudo?" "Relaunch with sudo?"; then
                exec sudo --preserve-env=FORENSIC_LANG,NO_COLOR,EVID_ROOT,AMB_SEAL_LOCK_WAIT -- bash "$AMB_ROOT/ambardfir.sh" "$@"
            fi
        fi
        AMB_ROOT_OK=0
    else
        AMB_ROOT_OK=1
    fi
}

elegir_idioma() {
    local r
    [ -n "${AMB_LANG_FIJO:-}" ] && return 0
    preguntar r "Idioma / Language [1=Español, 2=English] [1]: " "Idioma / Language [1=Español, 2=English] [1]: " 1
    case "$r" in 2) FORENSIC_LANG=EN ;; *) FORENSIC_LANG=ES ;; esac
    export FORENSIC_LANG
}

identificar_caso() {
    local c e x
    titulo "IDENTIFICACIÓN DEL CASO" "CASE IDENTIFICATION"
    preguntar c "Caso # [CASO-$(date -u +%Y%m%d)]: " "Case # [CASE-$(date -u +%Y%m%d)]: " "CASO-$(date -u +%Y%m%d)"
    preguntar e "Evidencia # [EV01]: " "Evidence # [EV01]: " "EV01"
    preguntar x "Examinador [$(amb_account)]: " "Examiner [$(amb_account)]: " "$(amb_account)"
    # El texto original queda en el diario; las carpetas usan la version saneada.
    FORENSIC_CASE="$c"; FORENSIC_EVID="$e"; FORENSIC_EXAMINER="$x"
    export FORENSIC_CASE FORENSIC_EVID FORENSIC_EXAMINER
    CASE_DIR="$EVID_ROOT/$(sanitize_name "$c")"
    LOG_DIR="$CASE_DIR/Logs"
    mkdir -p -- "$LOG_DIR" || { msg_err "No se pudo crear $LOG_DIR" "Could not create $LOG_DIR"; exit 1; }
    DEFAULT_DEST="$CASE_DIR/$(sanitize_name "$e")"
    if [ ! -f "$CASE_DIR/Caso.txt" ]; then
        {
            printf 'Caso: %s\nEvidencia inicial: %s\nExaminador: %s\nCreado (UTC): %s\nEquipo: %s\nCuenta: %s\nFramework: AMBARDFIR Linux %s\n' \
                "$c" "$e" "$x" "$(utcnow)" "$(amb_host)" "$(amb_account)" "$AMB_VERSION"
        } > "$CASE_DIR/Caso.txt"
    fi
    seal_track "$CASE_DIR/Caso.txt"
    log_event "Inicio de sesion AMBARDFIR Linux $AMB_VERSION. Caso: '$c'. Evidencia: '$e'. Examinador declarado: '$x'. Kernel: $(uname -sr). Root: $AMB_ROOT_OK."
}

verificacion_arranque() {
    local n p ok=0 falta=0
    titulo "VERIFICACIÓN DEL ENTORNO" "ENVIRONMENT CHECK"
    printf '  %-12s %s\n' "Sistema" "$(. /etc/os-release 2>/dev/null; printf '%s' "${PRETTY_NAME:-$(uname -s)}") - $(uname -r) - $(uname -m)"
    if grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
        msg_warn "Entorno WSL detectado: la RAM y los discos son los de la máquina virtual de WSL, no los de Windows." "WSL detected: RAM and disks are those of the WSL virtual machine, not Windows."
        log_event "Entorno WSL detectado ($(uname -r)): la memoria y los discos accesibles son los de la maquina virtual de WSL."
    fi
    p="$(amb_faltan "$AMB_REQ_RECOMENDADOS")"
    if [ -n "$p" ]; then
        msg_warn "Faltan utilidades recomendadas: $p. Los módulos de discos y de bloqueo quedan limitados; la comprobación de disco de origen/destino usa el sistema de archivos." "Missing recommended utilities: $p. Disk and write-block modules are limited; the source/destination disk check falls back to the filesystem."
        log_event "LIMITACION: faltan utilidades recomendadas ($p). Modulos de discos y bloqueo limitados."
    fi
    for n in $AMB_TOOL_LIST; do
        p="$(tool_path "$n")"
        if [ -n "$p" ]; then ok=$((ok + 1)); printf '  %s[ OK ]%s %-12s %s %s(%s)%s\n' "$C_OK" "$C_RESET" "$n" "$p" "$C_DIM" "$(tool_origin "$p")" "$C_RESET"
        else falta=$((falta + 1)); printf '  %s[ -- ]%s %-12s %s\n' "$C_DIM" "$C_RESET" "$n" "$(T 'no disponible' 'not available')"; fi
    done
    p="$(tool_path sha256sum)"
    if [ "$(tool_origin "$p")" != "MEDIO DEL EXAMINADOR" ]; then
        msg_warn "El motor de hash es el del sistema analizado ($p). Para casos reales, lleve un sha256sum estático en herramientas/bin." "The hash engine is the analyzed system's ($p). For real cases, carry a static sha256sum in herramientas/bin."
        log_event "LIMITACION: motor de hash del sistema analizado ($p), no del medio del examinador. Un binario manipulado podria devolver un valor falso."
    fi
    printf '\n  %s: %s OK, %s %s\n' "$(T 'Herramientas' 'Tools')" "$ok" "$falta" "$(T 'no disponibles (sus módulos lo dirán al usarlos)' 'not available (their modules will say so when used)')"
}

# ---------------------------------------------------------------------------
# pedir_destino <var> <por_defecto> <modulo> <BLOQUEAR|AVISAR|-> <origen> [NO_DENTRO]
# Bucle unico de destino: 0 cancela (devuelve 1), se valida, se recorta la barra final y
# se comprueba que no esta en el disco de origen. Con NO_DENTRO (el origen es una carpeta que se
# va a copiar) tampoco puede ser esa carpeta ni estar dentro de ella.
# ---------------------------------------------------------------------------
pedir_destino() {
    local __var="$1" def="$2" mod="$3" modo="$4" src="$5" dentro="${6:-}" d
    while :; do
        preguntar d "Ruta de destino [Enter = $def] (0=cancelar): " "Destination path [Enter = $def] (0=cancel): " "$def"
        [ "$d" = "0" ] || [ -n "${AMB_EOF:-}" ] && return 1
        # Primero la forma de la ruta, el origen y su disco; solo despues se crea la carpeta: un
        # destino rechazado no deja ninguna carpeta ni archivo en la evidencia.
        if ! validate_dest_dir "$d" SIN_CREAR; then msg_err "$VD_WHY" "$VD_WHY"; continue; fi
        trim_dest_slash d
        if [ "$dentro" = NO_DENTRO ] && dest_inside_source "$d" "$src"; then
            msg_err "El destino está dentro del origen: la copia se copiaría a sí misma." "The destination is inside the source: the copy would copy itself."
            [ "$src" = / ] && msg_info "Con / como origen cualquier destino queda dentro: copie por separado las carpetas que necesite (/etc, /home, /var...)." "With / as the source any destination is inside it: copy the folders you need separately (/etc, /home, /var...)."
            log_event "$mod: destino $d dentro del origen $src. Rechazado sin crear nada; se vuelve a pedir el destino."
            continue
        fi
        if [ "$modo" != "-" ] && [ -n "$src" ] && ! check_dest_not_source "$d" "$src" "$mod" "$modo"; then continue; fi
        if ! validate_dest_dir "$d"; then msg_err "$VD_WHY" "$VD_WHY"; continue; fi
        printf -v "$__var" '%s' "$d"
        return 0
    done
}

# Carpeta de evidencia de un modulo: <destino>/<equipo>/<Modulo>. Su diario propio.
abrir_evidencia() {
    EVID_DIR="$1/$(sanitize_name "$(amb_host)")/$2"
    mkdir -p -- "$EVID_DIR" || { msg_err "No se pudo crear $EVID_DIR" "Could not create $EVID_DIR"; EVID_DIR=''; return 1; }
    HE_MODO=''
    return 0
}
cerrar_evidencia() { sellar "$1"; EVID_DIR=''; }

requiere_root() {
    [ "${AMB_ROOT_OK:-0}" = 1 ] && return 0
    msg_err "Este módulo necesita root." "This module needs root."
    pausa; return 1
}

ver_registro_comandos() {
    titulo "REGISTRO DE COMANDOS EJECUTADOS" "EXECUTED COMMANDS LOG"
    if [ -s "$LOG_DIR/Forensic_Commands.log" ]; then
        if command -v less >/dev/null 2>&1 && [ -t 1 ]; then less -R "$LOG_DIR/Forensic_Commands.log"; else cat "$LOG_DIR/Forensic_Commands.log"; fi
    else
        msg_info "Aún no se ha ejecutado ningún comando externo en esta sesión." "No external command has been run in this session yet."
    fi
    pausa
}

salir() {
    log_event "Fin de sesion AMBARDFIR Linux."
    sellar "Cierre de la sesion"
    echo
    titulo "CIERRE" "CLOSING"
    msg_info "Anote en el formulario de cadena de custodia el hash del último sello:" "Write the hash of the last seal in the chain of custody form:"
    printf '  %s%s%s\n' "$C_OK" "${LAST_SEAL:-?}" "$C_RESET"
    msg_info "Verificación: Linux/verificar_sellos.sh \"$LOG_DIR\"" "Verification: Linux/verificar_sellos.sh \"$LOG_DIR\""
    exit 0
}

# ---------------------------------------------------------------------------
# Senales fuera de una adquisicion. Dentro de acquire, CTRL+C lo atiende acquire.
# amb_cierre_senal <senal>: termina el grupo de procesos de la herramienta en curso (si la
# hay) y lo registra, marca INCOMPLETO el informe de hash a medias, sella y sale con 130.
# ---------------------------------------------------------------------------
amb_cierre_senal() {
    local s="$1"
    trap '' INT TERM HUP
    echo
    if [ -n "${ACQ_CPID:-}" ] && kill -0 "$ACQ_CPID" 2>/dev/null; then
        kill -TERM -- "-$ACQ_CPID" 2>/dev/null || kill -TERM "$ACQ_CPID" 2>/dev/null
        log_cmd "$ACQ_LABEL" "$ACQ_VER" "$ACQ_CMD" "$ACQ_U0" "$(utcnow)" "$(( $(epoch) - ACQ_T0 ))" "130 (interrumpido por la senal $s)"
        log_event "$ACQ_LABEL INTERRUMPIDO por la senal $s: se termino el grupo de procesos de la herramienta. La salida queda INCOMPLETA." "$ACQ_LABEL" "ABORTADO"
        seal_track "$LOG_DIR/Forensic_Commands.log"
        ACQ_CPID=''
    fi
    # Un contenedor en pausa por docker_exportar no puede quedarse congelado en el sistema analizado.
    [ -n "${DK_PAUSA_ID:-}" ] && docker_reanudar
    if [ -n "${HE_REP:-}" ] && [ -f "$HE_REP" ]; then
        printf '# INCOMPLETO: calculo de hash interrumpido por la senal %s.\n' "$s" >> "$HE_REP"
        seal_track "$HE_REP"
        log_event "Informe de hash $HE_REP INCOMPLETO: calculo interrumpido por la senal $s." "HASH" "INCOMPLETO"
    fi
    log_event "Sesion interrumpida por la senal $s."
    sellar "Cierre por senal $s"
    exit 130
}
# CTRL+C fuera de acquire (hash, relectura del origen, copia de VM, menus): se pregunta.
amb_ctrl_c() {
    echo
    log_event "CTRL+C recibido fuera de una adquisicion${HE_REP:+ durante el calculo del hash ($HE_REP)}. Si habia una operacion en curso (hash, relectura, copia) se ha interrumpido." "SESION" "INTERRUMPIDO"
    if confirmar "¿Cerrar AMBARDFIR? (se sellan los registros)" "Close AMBARDFIR? (the logs are sealed)"; then
        amb_cierre_senal INT
    fi
    msg_warn "Se continúa. La operación interrumpida queda registrada como INCOMPLETA." "Continuing. The interrupted operation is logged as INCOMPLETE."
}

menu_principal() {
    local op
    while :; do
        echo
        cabecera
        printf '1. %s\n' "$(T 'Volcado de Memoria RAM' 'RAM Memory Dump')"
        printf '2. %s\n' "$(T 'Triaje (UAC)' 'Triage (UAC)')"
        printf '3. %s\n' "$(T 'Adquisición (Discos/Particiones/Copia lógica/Cifrado)' 'Acquisition (Disks/Partitions/Logical copy/Encryption)')"
        printf '4. %s\n' "$(T 'Máquinas Virtuales (KVM/QEMU, VirtualBox, VMware)' 'Virtual Machines (KVM/QEMU, VirtualBox, VMware)')"
        printf '5. %s\n' "Docker / Podman"
        printf '6. %s\n' "$(T 'Dispositivos Android (ADB)' 'Android Devices (ADB)')"
        printf '7. %s\n' "$(T 'Write Blocker (Bloqueo/Desbloqueo de Escritura)' 'Write Blocker (Block/Unblock Writes)')"
        printf '8. %s\n' "$(T 'Ver Registro de Comandos Ejecutados' 'View Executed Commands Log')"
        printf '9. %s\n' "Idioma / Language"
        printf '0. %s\n' "$(T 'Salir' 'Exit')"
        printf '%s%s%s\n' "$C_DIM" "$(T '  Orden de volatilidad: primero RAM (1), luego triaje (2), después discos (3).' '  Order of volatility: RAM first (1), then triage (2), then disks (3).')" "$C_RESET"
        printf '%s%s%s\n' "$C_DIM" "$(T '  Bloquee la escritura (7) ANTES de imagenar un disco.' '  Block writes (7) BEFORE imaging a disk.')" "$C_RESET"
        preguntar op "Selecciona una opción: " "Select an option: "
        case "$op" in
            1) modulo_ram ;;
            2) modulo_triaje ;;
            3) modulo_discos ;;
            4) modulo_vm ;;
            5) modulo_docker ;;
            6) modulo_adb ;;
            7) modulo_bloqueo ;;
            8) ver_registro_comandos ;;
            9) if [ "$FORENSIC_LANG" = EN ]; then FORENSIC_LANG=ES; else FORENSIC_LANG=EN; fi; export FORENSIC_LANG ;;
            0) salir ;;
            '') if [ -n "${AMB_EOF:-}" ]; then salir; fi ;;
        esac
    done
}

main() {
    comprobar_ruta_framework
    elegir_idioma
    comprobar_root "$@"
    identificar_caso
    verificacion_arranque
    tools_inventory
    sellar "Inicio de la sesion"
    # TERM/HUP: cierre ordenado con sello (y la herramienta en curso terminada y registrada).
    # INT fuera de acquire: se pregunta; el informe de hash a medias queda INCOMPLETO.
    trap 'amb_cierre_senal TERM' TERM
    trap 'amb_cierre_senal HUP' HUP
    trap 'amb_ctrl_c' INT
    menu_principal
}

if [ "${AMB_SOURCE_ONLY:-}" != "1" ]; then main "$@"; fi
