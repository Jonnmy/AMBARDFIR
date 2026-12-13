# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 6: dispositivos Android por ADB.
# Adquisicion LOGICA: solo lo que el usuario "shell" de Android puede leer (sin root en el
# dispositivo no hay /data de otras apps). Requiere depuracion USB autorizada en el telefono.

# Comilla simple para la shell del DISPOSITIVO (adb shell pasa una cadena a /system/bin/sh).
adb_q() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

adb_info() {
    local s="$1" b
    b="$EVID_DIR/$(prefijo_unico "$EVID_DIR" info)"
    # Cada consulta por separado: codigo, hora y duracion REALES en Forensic_Commands.log.
    acquire_salida "ADB_getprop" "$ADBV" "${b}_getprop.txt" -- "$ADB" -s "$s" shell getprop
    acquire_salida "ADB_paquetes" "$ADBV" "${b}_paquetes.txt" -- "$ADB" -s "$s" shell pm list packages -f -U
    acquire_salida "ADB_bateria" "$ADBV" "${b}_bateria.txt" -- "$ADB" -s "$s" shell dumpsys battery
    acquire_salida "ADB_fecha" "$ADBV" "${b}_fecha_dispositivo.txt" -- "$ADB" -s "$s" shell date
    acquire_salida "ADB_auto_time" "$ADBV" "${b}_fecha_dispositivo.txt" -- "$ADB" -s "$s" shell settings get global auto_time
    acquire_salida "ADB_logcat" "$ADBV" "${b}_logcat.txt" -- "$ADB" -s "$s" logcat -d -v threadtime,UTC
    printf 'Hora UTC del equipo del examinador al consultar: %s\n' "$(utcnow)" >> "${b}_fecha_dispositivo.txt"
    log_event "ADB $s: propiedades, paquetes, bateria, fecha del dispositivo y logcat recogidos."
}

adb_pull() {
    local s="$1" p out rc
    preguntar p "Ruta en el dispositivo [/sdcard]: " "Path on the device [/sdcard]: " /sdcard
    case "$p" in /*) ;; *) msg_err "La ruta debe ser absoluta." "The path must be absolute."; return 0 ;; esac
    # </dev/null: "adb shell" lee la entrada estandar y se comeria lo que teclee el examinador.
    "$ADB" -s "$s" shell "ls -la $(adb_q "$p")" </dev/null > "$EVID_DIR/$(nombre_unico "$EVID_DIR" "listado_$(sanitize_name "${p//\//_}").txt")" 2>&1
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "pull$(sanitize_name "${p//\//_}")")"
    mkdir -p -- "$out"
    # adb pull -a conserva las fechas; la ruta va por el protocolo sync, no por una shell.
    acquire "ADB_pull" "$ADBV" "$EVID_DIR/pull_errores.log" -- "$ADB" -s "$s" pull -a -- "$p" "$out"; rc=$?
    # adb pull de una carpeta que el usuario shell no puede leer termina con codigo 0 y
    # "0 files pulled": no hay que darlo por adquirido.
    if [ -z "$(find "$out" -type f -print -quit 2>/dev/null)" ]; then
        msg_warn "adb pull no copió ningún archivo (código $rc): la ruta está vacía o el usuario shell de Android no puede leerla." "adb pull copied no files (code $rc): the path is empty or the Android shell user cannot read it."
        log_event "ADB pull de $p: 0 archivos copiados (codigo $rc). Ruta vacia o sin permiso de lectura para el usuario shell: NO se ha obtenido contenido (vease el listado)." "ADB_pull" "AVISO"
        # Solo carpetas VACIAS (adb crea la subcarpeta aunque no pueda leer nada); nunca archivos.
        find "$out" -depth -type d -empty -delete 2>/dev/null
        return 0
    fi
    if [ "$rc" -ne 0 ]; then
        msg_warn "adb pull terminó con el código $rc: copia PARCIAL (archivos sin permiso de lectura)." "adb pull exited with code $rc: PARTIAL copy (unreadable files)."
        log_event "ADB pull de $p: codigo $rc, copia PARCIAL." "ADB_pull" "PARCIAL"
        hash_evidence "$out" DIR "$out.hash.txt" "ADB_pull" PARCIAL
    else
        hash_evidence "$out" DIR "$out.hash.txt" "ADB_pull"
    fi
}

adb_bugreport() {
    local s="$1" out rc
    msg_info "El bugreport puede tardar varios minutos." "The bugreport can take several minutes."
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" bugreport.zip)"
    acquire "ADB_bugreport" "$ADBV" "$EVID_DIR/bugreport_errores.log" -- "$ADB" -s "$s" bugreport "$out"; rc=$?
    [ "$rc" -ne 0 ] || [ ! -s "$out" ] && { log_event "ADB bugreport FALLIDO (codigo $rc)." "ADB_bugreport" "ERROR"; return 1; }
    hash_evidence "$out" FILE "$out.hash.txt" "ADB_bugreport"
}

modulo_adb() {
    local s op dest
    ADB="$(tool_path adb)"
    [ -z "$ADB" ] && { msg_err "adb no está disponible (Android platform-tools)." "adb is not available (Android platform-tools)."; pausa; return 0; }
    ADBV="$(tool_version "$ADB")"
    titulo "DISPOSITIVOS ANDROID (ADB)" "ANDROID DEVICES (ADB)"
    "$ADB" devices -l 2>&1
    preguntar s "Número de serie del dispositivo (0=volver): " "Device serial (0=back): "
    [ "$s" = 0 ] || [ -z "$s" ] && return 0
    if [ "$("$ADB" -s "$s" get-state 2>/dev/null)" != device ]; then
        msg_err "El dispositivo $s no está disponible o no ha autorizado la depuración USB." "Device $s is not available or has not authorized USB debugging."
        pausa; return 0
    fi
    pedir_destino dest "$DEFAULT_DEST" "Android" "-" "" || return 0
    abrir_evidencia "$dest" "Android_$(sanitize_name "$s")" || return 0
    log_event "Adquisicion logica Android por ADB del dispositivo $s ($ADBV). Solo se obtiene lo legible por el usuario shell."
    adb_info "$s"
    while :; do
        printf '1. %s\n2. %s\n0. %s\n' "$(T 'Copiar una ruta del dispositivo (adb pull)' 'Copy a device path (adb pull)')" "$(T 'Bugreport completo' 'Full bugreport')" "$(T 'Terminar' 'Finish')"
        preguntar op "Selecciona una opción: " "Select an option: "
        case "$op" in 1) adb_pull "$s" ;; 2) adb_bugreport "$s" ;; *) break ;; esac
        [ -n "${AMB_EOF:-}" ] && break
    done
    HE_MODO="${HE_MODO:-}"
    hash_evidence "$EVID_DIR" DIR "$EVID_DIR/Android_hashes_$(utcnow COMPACT).txt" "Android"
    pausa; cerrar_evidencia "Android $s"
}
