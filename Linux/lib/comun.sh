# shellcheck shell=bash
# AMBARDFIR Linux v3.1 - Biblioteca comun: idioma, colores, tiempo, diario, registro de
# comandos, saneado de nombres, validacion de destinos, espacio libre y confirmaciones.
# Equivalente de las subrutinas comunes de Windows\AMBARDFIR.bat. Se carga con "source".

# ---------------------------------------------------------------------------
# Idioma: T "texto en espanol" "text in English"
# ---------------------------------------------------------------------------
: "${FORENSIC_LANG:=ES}"
T() { if [ "$FORENSIC_LANG" = "EN" ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }

# Colores solo si la salida es una terminal y no se pidio lo contrario (NO_COLOR).
amb_colores() {
    if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
        C_TITLE=$'\e[1;36m'; C_OK=$'\e[32m'; C_WARN=$'\e[33m'; C_ERR=$'\e[1;31m'
        C_TEXT=$'\e[37m'; C_DIM=$'\e[90m'; C_PROMPT=$'\e[1;33m'; C_RESET=$'\e[0m'
    else
        C_TITLE=''; C_OK=''; C_WARN=''; C_ERR=''; C_TEXT=''; C_DIM=''; C_PROMPT=''; C_RESET=''
    fi
}
amb_colores

msg_ok()   { printf '%s[+] %s%s\n' "$C_OK" "$(T "$1" "$2")" "$C_RESET"; }
msg_info() { printf '%s[i] %s%s\n' "$C_TEXT" "$(T "$1" "$2")" "$C_RESET"; }
msg_warn() { printf '%s[i] %s%s\n' "$C_WARN" "$(T "$1" "$2")" "$C_RESET"; }
msg_err()  { printf '%s[-] %s%s\n' "$C_ERR" "$(T "$1" "$2")" "$C_RESET"; }
titulo()   { printf '\n%s=== %s ===%s\n' "$C_TITLE" "$(T "$1" "$2")" "$C_RESET"; }

# preguntar <var> "pregunta ES" "question EN" [valor_por_defecto]
# Lee UNA linea de la entrada. Fin de entrada = cadena vacia (no bucle infinito).
preguntar() {
    local __v="$1" __r=''
    printf '%s%s%s' "$C_PROMPT" "$(T "$2" "$3")" "$C_RESET"
    # Fin de la entrada: se marca AMB_EOF para que ningun bucle de menu quede infinito.
    # Un read cortado por una senal atrapada (CTRL+C fuera de una adquisicion, codigo >128)
    # NO es fin de entrada.
    local __rc=0
    IFS= read -r __r || __rc=$?
    if [ "$__rc" -ne 0 ] && [ "$__rc" -le 128 ] && [ -z "$__r" ]; then AMB_EOF=1; fi
    __r="${__r%$'\r'}"
    if [ -z "$__r" ] && [ $# -ge 4 ]; then __r="$4"; fi
    printf -v "$__v" '%s' "$__r"
}

# confirmar "pregunta ES" "question EN" -> 0 si S/Y, 1 en otro caso. Acepta Y en ingles.
confirmar() {
    local r
    preguntar r "$1 [S/N]: " "$2 [Y/N]: "
    case "$r" in [SsYy]) return 0 ;; *) return 1 ;; esac
}

# confirmar_si "pregunta ES" "question EN" -> como confirmar, pero Enter (o fin de entrada) es SI.
confirmar_si() {
    local r
    preguntar r "$1 [S/n]: " "$2 [Y/n]: " S
    case "$r" in [SsYy]) return 0 ;; *) return 1 ;; esac
}

pausa() { local _p; preguntar _p "Pulse Enter para continuar..." "Press Enter to continue..."; }

# ---------------------------------------------------------------------------
# Tiempo. utcnow [COMPACT] -> 2026-11-29T06:30:31Z  o  20261129_063031Z
# Siempre UTC (date -u): la hora local y su zona no entran en ningun registro.
# ---------------------------------------------------------------------------
utcnow() {
    if [ "${1:-}" = "COMPACT" ]; then date -u +%Y%m%d_%H%M%SZ; else date -u +%Y-%m-%dT%H:%M:%SZ; fi
}
epoch() { date -u +%s; }
# duracion <segundos> -> HH:MM:SS (horas sin tope: 25 h es 25:00:00, no 01:00:00)
duracion() {
    local s="$1"; [ "$s" -lt 0 ] 2>/dev/null && { printf 'N/D'; return; }
    printf '%02d:%02d:%02d' $((s / 3600)) $((s % 3600 / 60)) $((s % 60))
}

# es_sha256 <texto> -> 0 si son 64 hex en minusculas.
es_sha256() { [[ "${1:-}" =~ ^[0-9a-f]{64}$ ]]; }
# sha256_de <archivo|dispositivo> -> su SHA-256, o NADA (codigo 1) si el calculo no termino: ilegible,
# error de lectura o cortado con CTRL+C. Quien compare debe tratar "nada" como SIN VERIFICAR, nunca
# como distinto. Lee por la entrada estandar porque, si el nombre lleva "\" o un salto de linea,
# sha256sum antepone "\" al hash y la comparacion daria distinto sin serlo.
sha256_de() {
    local h
    h="$({ sha256sum < "$1"; } 2>/dev/null)" || return 1
    h="${h%% *}"
    es_sha256 "$h" && printf '%s' "$h"
}

# ---------------------------------------------------------------------------
# Identidad del equipo y del operador (cabecera de cada asiento del diario)
# ---------------------------------------------------------------------------
amb_host()    { hostname 2>/dev/null || uname -n; }
amb_account() { id -un 2>/dev/null || printf '%s' "${USER:-?}"; }

# ---------------------------------------------------------------------------
# Requisitos. IMPRESCINDIBLES: sin ellos el diario, el hash o los sellos saldrian mal sin
# avisar (p. ej. la imagen de Fedora para WSL no trae awk), asi que no se arranca.
# RECOMENDADOS: sin ellos hay modulos limitados (discos, write blocker); se avisa y registra.
# ---------------------------------------------------------------------------
AMB_REQ_IMPRESCINDIBLES="awk sed grep find sort head tail cut tr wc date stat sha256sum mkdir df id uname xargs realpath"
AMB_REQ_RECOMENDADOS="lsblk findmnt blockdev setsid flock timeout"
# amb_faltan <lista> -> imprime los que faltan (vacio si estan todos)
amb_faltan() { local t f=''; for t in $1; do command -v "$t" >/dev/null 2>&1 || f="$f $t"; done; printf '%s' "${f# }"; }
# amb_faltan_gnu -> opciones GNU que el framework usa y que BusyBox no tiene (vacio si estan).
# realpath -m: sin el, la comprobacion "destino dentro del origen" no se podria hacer.
amb_faltan_gnu() {
    local f=''
    realpath -m -- /amb_prueba/x >/dev/null 2>&1 || f="$f realpath-m"
    find / -maxdepth 0 -printf '' >/dev/null 2>&1 || f="$f find-printf"
    printf '%s' "${f# }"
}

# ---------------------------------------------------------------------------
# Diario. Formato identico al de Windows:
# [UTC] [HOST - cuenta] [Examinador: X] [SISTEMA] [-] [CATEGORIA] [ESTADO] texto
# Se escribe en el diario global de la sesion y, si hay carpeta de evidencia, en el
# Forensic_Journal.log de esa evidencia. Solo se ANADE: nunca se reescribe.
# ---------------------------------------------------------------------------
log_event() {
    local texto="$1" cat="${2:-EVENTO}" est="${3:-}" linea
    linea="[$(utcnow)] [$(amb_host) - $(amb_account)] [Examinador: ${FORENSIC_EXAMINER:--}] [SISTEMA] [-] [$cat]"
    [ -n "$est" ] && linea="$linea [$est]"
    linea="$linea $texto"
    # Un asiento que no se puede anadir (disco lleno, medio protegido, permisos) no se pierde en
    # silencio: se avisa una vez por archivo (log_fallo_escritura, sin volver a log_event).
    if [ -n "${LOG_DIR:-}" ] && [ -d "$LOG_DIR" ]; then
        { printf '%s\n' "$linea" >> "$LOG_DIR/Forensic_Journal_Global.log"; } 2>/dev/null || log_fallo_escritura "$LOG_DIR/Forensic_Journal_Global.log"
    fi
    if [ -n "${EVID_DIR:-}" ] && [ -d "$EVID_DIR" ]; then
        { printf '%s\n' "$linea" >> "$EVID_DIR/Forensic_Journal.log"; } 2>/dev/null || log_fallo_escritura "$EVID_DIR/Forensic_Journal.log"
        seal_track "$EVID_DIR/Forensic_Journal.log"
    fi
    return 0
}
# log_fallo_escritura <diario>: aviso UNICO por archivo (error estandar y pantalla) de que el
# diario no admite escritura. No escribe en ningun diario: no hay recursion.
log_fallo_escritura() {
    case "${AMB_LOG_FALLO:-}" in *"|$1|"*) return 0 ;; esac
    AMB_LOG_FALLO="${AMB_LOG_FALLO:-|}$1|"
    printf 'AVISO: no se pudo anadir un asiento al diario %s (disco lleno, medio protegido o sin permisos). Los asientos siguientes de ese diario pueden perderse.\n' "$1" >&2
    msg_warn "No se puede escribir en el diario $1: los asientos se están perdiendo. Revise el destino." "The journal $1 cannot be written: entries are being lost. Check the destination."
}

# Registro de comandos externos (Forensic_Commands.log): herramienta, version, comando
# exacto, hora UTC de inicio y fin, duracion y codigo de salida REAL.
log_cmd() {
    # log_cmd <etiqueta> <version> <comando> <inicio_utc> <fin_utc> <segundos> <codigo>
    [ -n "${LOG_DIR:-}" ] && [ -d "$LOG_DIR" ] || return 0
    {
        printf '[%s] [%s - %s] [Examinador: %s] [%s]\n' "$5" "$(amb_host)" "$(amb_account)" "${FORENSIC_EXAMINER:--}" "$1"
        printf '    herramienta : %s\n' "$2"
        printf '    comando     : %s\n' "$3"
        printf '    inicio      : %s\n' "$4"
        printf '    fin         : %s\n' "$5"
        printf '    duracion    : %s\n' "$(duracion "$6")"
        printf '    codigo      : %s\n' "$7"
    } >> "$LOG_DIR/Forensic_Commands.log"
}

# ---------------------------------------------------------------------------
# Saneado de nombres (equivalente de :SANITIZE_NAME / :SANITIZE_FILENAME).
# sanitize_name <texto> [max] -> nombre seguro para carpeta: sin / \ : * ? " < > | ni
# controles, sin "..", sin espacios ni puntos al final, longitud limitada. Nunca vacio.
# ---------------------------------------------------------------------------
sanitize_name() {
    local s="$1" max="${2:-64}"
    s="$(printf '%s' "$s" | LC_ALL=C tr -d '\000-\037\177' | LC_ALL=C sed -e 's#[/\\:*?"<>|]#_#g' -e 's#\.\.#_#g')"
    s="${s#"${s%%[![:space:]]*}"}"
    while [ -n "$s" ] && { [ "${s%.}" != "$s" ] || [ "${s% }" != "$s" ]; }; do s="${s%?}"; done
    # Prefijo "_" ante nombres reservados de Windows: la evidencia puede acabar en un
    # medio NTFS/exFAT que se abrira en Windows.
    case "$(printf '%s' "$s" | tr '[:lower:]' '[:upper:]')" in
        CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9]|CON.*|PRN.*|AUX.*|NUL.*|COM[1-9].*|LPT[1-9].*) s="_$s" ;;
    esac
    s="${s:0:$max}"
    [ -z "$s" ] && s="SIN_DATO"
    printf '%s' "$s"
}
# sanitize_filename <nombre> -> como sanitize_name pero conserva la extension al recortar
sanitize_filename() {
    local n="$1" base ext
    n="$(sanitize_name "$n" 255)"
    [ "$n" = "SIN_DATO" ] && { printf 'evidencia_sin_nombre'; return; }
    case "$n" in
        .*.*|[!.]*.*) ext=".${n##*.}"; base="${n%.*}" ;;
        *) ext=''; base="$n" ;;
    esac
    [ "${#ext}" -gt 16 ] && { base="$n"; ext=''; }
    base="${base:0:$((64 - ${#ext}))}"
    [ -z "$base" ] && base='evidencia_sin_nombre'
    printf '%s%s' "$base" "$ext"
}

# ---------------------------------------------------------------------------
# Destinos
# ---------------------------------------------------------------------------
# trim_dest_slash <var>: quita las barras finales salvo en "/" (equivalente RR-06).
trim_dest_slash() {
    local __n="$1" __v="${!1}"
    while [ "${#__v}" -gt 1 ] && [ "${__v%/}" != "$__v" ]; do __v="${__v%/}"; done
    printf -v "$__n" '%s' "$__v"
}

# validate_dest_dir <ruta> [SIN_CREAR]: absoluta, sin caracteres de control, creable y
# escribible. Deja el motivo en VD_WHY y devuelve 0/1. La prueba de escritura usa un nombre
# unico y se borra: no queda ningun archivo ajeno en la carpeta de la evidencia.
# Con SIN_CREAR solo se comprueba la forma de la ruta (no se crea ni se escribe nada): asi
# se aplica antes la comprobacion de disco de origen y un destino bloqueado no deja rastro.
validate_dest_dir() {
    local d="$1" t
    VD_WHY=''
    case "$d" in
        /*) ;;
        *) VD_WHY="$(T 'La ruta debe ser absoluta (empezar por /).' 'The path must be absolute (start with /).')"; return 1 ;;
    esac
    if printf '%s' "$d" | LC_ALL=C grep -q '[[:cntrl:]]'; then
        VD_WHY="$(T 'La ruta contiene caracteres de control.' 'The path contains control characters.')"; return 1
    fi
    [ "${2:-}" = SIN_CREAR ] && return 0
    if ! mkdir -p -- "$d" 2>/dev/null; then
        VD_WHY="$(T 'No se pudo crear la carpeta.' 'The folder could not be created.')"; return 1
    fi
    t="$d/.amb_prueba_escritura_$$_$RANDOM"
    if ! ( : > "$t" ) 2>/dev/null; then
        VD_WHY="$(T 'La carpeta no admite escritura (medio protegido o sin permisos).' 'The folder is not writable (protected medium or no permission).')"; return 1
    fi
    rm -f -- "$t"
    return 0
}

# Disco fisico (nombre de lsblk, p. ej. sda, nvme0n1, loop3) que contiene una ruta o un
# dispositivo. Vacio si no se puede resolver (overlay, 9p, drvfs, red...).
disk_of_path() {
    local src
    # Con varios montajes en la misma carpeta findmnt los lista todos: el que se ve es el ULTIMO.
    src="$(findmnt -n -o SOURCE -T "$1" 2>/dev/null | tail -n1)"
    src="${src%%\[*}"
    case "$src" in /dev/*) disk_of_dev "$src" ;; *) printf '' ;; esac
}
# disk_of_dev <dispositivo> -> discos de NIVEL SUPERIOR (sin padre) de los que depende, separados
# por espacios: sda2 -> sda; un LV de LVM, un mapeo LUKS o un md sobre sda2 y sdb1 -> "sda sdb".
disk_of_dev() {
    [ -b "$1" ] || { printf ''; return; }
    disk_roots_dev "$1"
}
# Recorrido inverso de lsblk (-s): el dispositivo y todos sus antecesores; se quedan los de TIPO
# disk o loop, que son los discos de verdad. (Antes se tomaban las filas sin PKNAME, pero en el
# recorrido inverso real la fila sin PKNAME es el propio dispositivo consultado: con un LV sobre el
# disco de origen se devolvia el LV y el destino no se bloqueaba. Hallado en la prueba real R2-11.)
# Si lsblk no admite -s, se usa el padre inmediato y se registra.
disk_roots_dev() {
    local d="$1" l pk
    l="$(lsblk -nrs -o NAME,TYPE "$d" 2>/dev/null | awk '$2 == "disk" || $2 == "loop" {print $1}' | sort -u | tr '\n' ' ')"
    l="${l% }"
    if [ -n "$l" ]; then printf '%s' "$l"; return; fi
    if command -v lsblk >/dev/null 2>&1 && ! lsblk -nrs -o NAME "$d" >/dev/null 2>&1; then
        log_event "LIMITACION: lsblk no permite el recorrido inverso (-s) para $d; se usa solo su disco padre inmediato (LVM, LUKS o md sobre una particion no se resuelven hasta el disco)."
    fi
    pk="$(lsblk -n -d -o PKNAME "$d" 2>/dev/null | head -n1 | tr -d ' ')"
    if [ -n "$pk" ]; then printf '%s' "$pk"; else lsblk -n -d -o NAME "$d" 2>/dev/null | head -n1 | tr -d ' '; fi
}
# padre_existente <ruta> -> la propia ruta o su antecesor mas cercano que ya existe.
padre_existente() {
    local p="$1"
    while [ ! -e "$p" ] && [ "$p" != / ] && [ -n "$p" ]; do p="$(dirname -- "$p")"; done
    printf '%s' "${p:-/}"
}
# Sistema de archivos (numero de dispositivo de stat) de una ruta existente.
fs_id_of() { stat -c %d -- "$1" 2>/dev/null; }

# check_dest_not_source <destino> <origen_disco|ruta_origen> <modulo> <modo>
# modo BLOQUEAR: el destino en el MISMO disco fisico que el origen no se permite
#   (imagen de disco, triaje; equivalente de :ADQ_CHECK_DEST_NOT_SOURCE).
# modo AVISAR: se avisa y se pide confirmacion, que queda en el diario
#   (RAM y copia logica; equivalente de :WARN_DEST_SAME_VOLUME).
# Devuelve 0 si se puede continuar, 1 si hay que volver a pedir el destino.
check_dest_not_source() {
    local dest="$1" src="$2" mod="$3" modo="$4" dd sd x mismo=0 pr
    # El destino puede no existir aun: se mira el antecesor existente (no se crea nada antes).
    pr="$(padre_existente "$dest")"
    dd="$(disk_of_path "$pr")"
    if [ -b "$src" ]; then sd="$(disk_of_dev "$src")"; else sd="$(disk_of_path "$src")"; fi
    if [ -n "$dd" ] && [ -n "$sd" ]; then
        # Mismo disco si los conjuntos de discos de nivel superior se cortan.
        for x in $dd; do case " $sd " in *" $x "*) mismo=1 ;; esac; done
    else
        # Sin disco resoluble (WSL drvfs, overlay, red): se compara el sistema de archivos.
        if [ ! -b "$src" ] && [ -e "$src" ] && [ "$(fs_id_of "$pr")" = "$(fs_id_of "$src")" ]; then mismo=1; fi
        if [ "$mismo" = 0 ] && [ -b "$src" ] && [ -z "$dd" ]; then
            log_event "$mod: no se pudo resolver en que disco fisico vive el destino $dest (sistema de archivos sin dispositivo de bloque). No se aplica la comprobacion de disco coincidente."
        fi
    fi
    [ "$mismo" = 0 ] && return 0
    echo
    if [ "$modo" = "BLOQUEAR" ]; then
        msg_err "El destino está en el MISMO disco que el origen. No se permite." "The destination is on the SAME disk as the source. Not allowed."
        msg_warn "Escribir ahí alteraría el origen mientras se lee (espacio no asignado, journal)." "Writing there would alter the source while it is read (unallocated space, journal)."
        msg_info "Use otro disco físico o un recurso de red." "Use another physical disk or a network share."
        log_event "BLOQUEADO: se intento fijar el destino $dest en el MISMO disco que el origen $src ($mod). El destino debe estar en un medio distinto del origen. Se vuelve a pedir el destino."
        return 1
    fi
    msg_warn "ADVERTENCIA: el destino $dest está en el MISMO disco que el origen ($src)." "WARNING: the destination $dest is on the SAME disk as the source ($src)."
    msg_warn "Escribir aquí sobrescribe espacio no asignado que podría contener evidencia." "Writing here overwrites unallocated space that may hold evidence."
    if confirmar "¿Continuar igualmente en el mismo volumen?" "Continue anyway on the same volume?"; then
        log_event "$mod: ADVERTENCIA ACEPTADA POR EL OPERADOR - el destino $dest esta en el mismo disco que el origen $src. La escritura de la evidencia sobrescribe espacio no asignado de ese disco."
        return 0
    fi
    log_event "$mod: destino $dest en el mismo disco que el origen $src. El operador NO lo acepto; se vuelve a pedir el destino."
    return 1
}

# ruta_en_fs <ruta absoluta> -> "mayor:menor:/ruta dentro de su sistema de archivos" (vacio sin findmnt).
# Una carpeta vista por dos rutas (montaje "bind", o el mismo volumen montado dos veces) da lo mismo.
ruta_en_fs() {
    local p="$1" e t r d
    command -v findmnt >/dev/null 2>&1 || return 0
    e="$(padre_existente "$p")"
    t="$(findmnt -n -o TARGET -T "$e" 2>/dev/null | tail -n1)"; r="$(findmnt -n -o FSROOT -T "$e" 2>/dev/null | tail -n1)"
    d="$(findmnt -n -o MAJ:MIN -T "$e" 2>/dev/null | tail -n1 | tr -d ' ')"
    [ -n "$t" ] && [ -n "$d" ] && case "$r" in /*) printf '%s:%s%s' "$d" "${r%/}" "${p#"${t%/}"}" ;; esac
    return 0
}
# dest_inside_source <destino> <origen>: 0 si el destino es el origen o esta dentro.
# Si no se pueden resolver las rutas (sin "realpath -m") se FALLA CERRADO: se trata como dentro.
dest_inside_source() {
    local d s fd fs
    d="$(realpath -m -- "$1" 2>/dev/null)"; s="$(realpath -m -- "$2" 2>/dev/null)"
    if [ -z "$d" ] || [ -z "$s" ]; then
        msg_err "No se pudo resolver la ruta real del destino o del origen (realpath -m): se rechaza el destino." "Could not resolve the real path of the destination or source (realpath -m): the destination is rejected."
        log_event "No se pudo resolver con realpath -m el destino $1 o el origen $2: se rechaza el destino por precaucion."
        return 0
    fi
    { [ "$d" = "$s" ] || [ "$s" = / ]; } && return 0
    case "$d/" in "$s"/*) return 0 ;; esac
    fd="$(ruta_en_fs "$d")"; fs="$(ruta_en_fs "$s")"
    if [ -n "$fd" ] && [ -n "$fs" ]; then case "${fd%/}/" in "${fs%/}"/*) return 0 ;; esac; fi
    return 1
}

# free_bytes <ruta> -> bytes libres (vacio si no se pudo medir; 0 es un valor real).
free_bytes() {
    local k
    k="$(df -Pk -- "$1" 2>/dev/null | awk 'NR==2{print $4}')"
    case "$k" in ''|*[!0-9]*) printf '' ;; *) printf '%s' "$((k * 1024))" ;; esac
}
# check_free_space <ruta> <bytes_necesarios> <modulo>: 0 si cabe o el operador acepta.
# Un destino no medible se registra y se continua (RR-07: vacio != 0 bytes).
check_free_space() {
    local libre need="$2"
    libre="$(free_bytes "$1")"
    if [ -z "$libre" ]; then
        msg_warn "No se pudo medir el espacio libre del destino." "Could not measure the destination free space."
        log_event "$3: espacio libre del destino $1 NO medible; se continua sin comprobacion."
        return 0
    fi
    [ -z "$need" ] || [ "$need" -le 0 ] 2>/dev/null && return 0
    [ "$libre" -ge "$need" ] && return 0
    msg_warn "Espacio libre insuficiente: $libre bytes libres, se necesitan $need." "Not enough free space: $libre bytes free, $need needed."
    if confirmar "¿Continuar igualmente?" "Continue anyway?"; then
        log_event "$3: espacio insuficiente en $1 ($libre libres, $need necesarios). El operador decidio continuar; la adquisicion puede quedar INCOMPLETA."
        return 0
    fi
    log_event "$3: espacio insuficiente en $1 ($libre libres, $need necesarios). Se vuelve a pedir el destino."
    return 1
}

# hay_con_prefijo <carpeta> <texto>: 0 si en la carpeta hay algo cuyo nombre empieza por ese texto.
# Todo va entre comillas menos el * final. "compgen -G" trataba como comodin los [ ] de la ruta, y
# en un destino como /mnt/caso[1] no se veia la evidencia anterior.
hay_con_prefijo() {
    local f
    for f in "$1/$2"*; do { [ -e "$f" ] || [ -L "$f" ]; } && return 0; done
    return 1
}
# nombre_unico <carpeta> <nombre>: si existe algo con ese nombre (o mismo nombre base),
# devuelve el nombre con sufijo UTC y, si aun coincide (dos en el mismo segundo), un contador.
# NUNCA se sobrescribe una evidencia anterior.
nombre_unico() {
    local dir="$1" n="$2" base ext u i=1
    base="${n%.*}"; ext=''; [ "$base" != "$n" ] && ext=".${n##*.}"
    if [ ! -e "$dir/$n" ] && [ ! -L "$dir/$n" ] && ! hay_con_prefijo "$dir" "$base."; then printf '%s' "$n"; return 0; fi
    u="${base}_$(utcnow COMPACT)"
    while [ -e "$dir/$u$ext" ] || [ -L "$dir/$u$ext" ]; do i=$((i + 1)); u="${base}_$(utcnow COMPACT)_$i"; done
    printf '%s%s' "$u" "$ext"
}

# prefijo_unico <dir> <prefijo>: prefijo libre para un GRUPO de archivos (<prefijo>_x.txt...).
# Si ya hay archivos con ese prefijo (otra adquisicion del mismo objetivo) se anade la hora
# UTC y, si aun coincide, un contador: nunca se sobrescribe evidencia ya sellada.
prefijo_unico() {
    local dir="$1" p="$2" c i=1
    _pu_usado() { hay_con_prefijo "$dir" "${1}_" || hay_con_prefijo "$dir" "$1." || [ -e "$dir/$1" ] || [ -L "$dir/$1" ]; }
    _pu_usado "$p" || { printf '%s' "$p"; return 0; }
    c="${p}_$(utcnow COMPACT)"
    while _pu_usado "$c"; do i=$((i + 1)); c="${p}_$(utcnow COMPACT)_$i"; done
    printf '%s' "$c"
}

# Bytes de un dispositivo de bloque (exacto, desde el kernel).
dev_bytes() { blockdev --getsize64 "$1" 2>/dev/null || cat "/sys/class/block/$(basename "$1")/size" 2>/dev/null | awk '{printf "%.0f\n", $1*512}'; }
