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

# adb_listar <serie> <ruta> <archivo>: lo que el usuario shell alcanza a ver bajo la ruta. Primera linea,
# el numero de archivos; segunda, el de enlaces simbolicos; despues, las carpetas que no puede abrir y
# AMB_FIN. Sin AMB_FIN el listado se corto (300 s, CTRL+C, desconexion) y no sirve para comparar. Sin
# "find" en el dispositivo (Android 5 y anteriores) la primera linea no es un numero.
# -H: solo se sigue el enlace de la propia ruta (/sdcard lo es).
adb_listar() {
    local q
    q="$(adb_q "$2")"
    timeout --foreground 300 "$ADB" -s "$1" shell "find -H $q -type f -print0 2>/dev/null | tr -cd '\\000' | wc -c; find -H $q -type l -print0 2>/dev/null | tr -cd '\\000' | wc -c; find -H $q -type f 2>&1 >/dev/null; echo AMB_FIN" </dev/null > "$3" 2>/dev/null
    seal_track "$3"
}

adb_pull() {
    local s="$1" p out rc lst n nl hay sin fin motivo='' duda=''
    preguntar p "Ruta en el dispositivo [/sdcard]: " "Path on the device [/sdcard]: " /sdcard
    case "$p" in /*) ;; *) msg_err "La ruta debe ser absoluta." "The path must be absolute."; return 0 ;; esac
    # </dev/null: "adb shell" lee la entrada estandar y se comeria lo que teclee el examinador.
    "$ADB" -s "$s" shell "ls -la $(adb_q "$p")" </dev/null > "$EVID_DIR/$(nombre_unico "$EVID_DIR" "listado_$(sanitize_name "${p//\//_}").txt")" 2>&1
    out="$EVID_DIR/$(prefijo_unico "$EVID_DIR" "pull$(sanitize_name "${p//\//_}")")"
    msg_info "Contando los archivos en el dispositivo..." "Counting the files on the device..."
    lst="${out}_dispositivo.txt"; adb_listar "$s" "$p" "$lst"
    n="$(head -n1 -- "$lst" | tr -d '\r ')"; case "$n" in ''|*[!0-9]*) n='' ;; esac
    nl="$(sed -n '2{p;q;}' "$lst" | tr -d '\r ')"; case "$nl" in ''|*[!0-9]*) nl=0 ;; esac
    sin="$(tail -n +3 -- "$lst" | grep -ciE 'permission denied|not permitted')"
    fin="$(tail -n1 -- "$lst" | tr -d '\r ')"
    mkdir -p -- "$out"
    # adb pull -a conserva las fechas; la ruta va por el protocolo sync, no por una shell.
    acquire "ADB_pull" "$ADBV" "$EVID_DIR/pull_errores.log" -- "$ADB" -s "$s" pull -a -- "$p" "$out"; rc=$?
    hay="$(find "$out" -type f -print0 2>/dev/null | tr -cd '\000' | wc -c)"
    # adb pull de una carpeta que el usuario shell no puede leer termina con codigo 0 y
    # "0 files pulled": no hay que darlo por adquirido.
    if [ "$hay" -eq 0 ]; then
        if [ "${ACQ_ABORTED:-0}" = 1 ]; then
            msg_warn "adb pull abortado antes de copiar ningún archivo." "adb pull aborted before copying any file."
            log_event "ADB pull de $p abortado por el operador: 0 archivos copiados. NO se ha obtenido contenido." "ADB_pull" "ABORTADO"
        else
            msg_warn "adb pull no copió ningún archivo (código $rc): la ruta está vacía o el usuario shell de Android no puede leerla." "adb pull copied no files (code $rc): the path is empty or the Android shell user cannot read it."
            log_event "ADB pull de $p: 0 archivos copiados (codigo $rc). Ruta vacia o sin permiso de lectura para el usuario shell: NO se ha obtenido contenido (vease el listado)." "ADB_pull" "AVISO"
        fi
        # Solo carpetas VACIAS (adb crea la subcarpeta aunque no pueda leer nada); nunca archivos.
        find "$out" -depth -type d -empty -delete 2>/dev/null
        return 0
    fi
    # El codigo de adb no basta: las subcarpetas sin permiso se las salta y devuelve 0, y en el primer
    # ARCHIVO que no puede leer se para y deja sin copiar todo lo que venia detras.
    if [ "${ACQ_ABORTED:-0}" = 1 ]; then motivo="abortado por el operador"
    elif [ "$rc" -ne 0 ]; then motivo="adb se detuvo con el codigo $rc (se para en el primer archivo que no puede leer o al perder la conexion)"
    elif [ "$sin" -gt 0 ]; then motivo="adb devolvio 0 pero se salto $sin carpetas que el usuario shell no puede abrir"
    elif [ -n "$n" ] && [ "$hay" -lt "$n" ]; then motivo="adb devolvio 0 pero hay menos archivos que en el dispositivo"; fi
    # Con adb 34.0.5 y Android 11 los enlaces se los salta (medido); otras versiones copian el archivo
    # al que apuntan. Se cuentan aparte y el recuento de archivos no los incluye.
    if [ -n "$n" ] && [ "$nl" -gt 0 ]; then
        msg_info "$nl enlaces simbólicos en el dispositivo: según la versión, adb se los salta o copia el archivo al que apuntan." "$nl symbolic links on the device: depending on the version, adb skips them or copies the file they point to."
        log_event "ADB pull de $p: hay $nl enlaces simbolicos en el dispositivo; adb se los salta o copia el archivo al que apuntan, segun la version (no se cuentan como archivos visibles)." "ADB_pull" "INFO"
    fi
    if [ -n "$motivo" ]; then
        msg_warn "Copia PARCIAL: $hay archivos copiados de ${n:-?} que se ven en el dispositivo; $motivo." "PARTIAL copy: $hay files copied out of ${n:-?} visible on the device (adb code $rc, $sin folders without permission)."
        msg_info "Detalle en $lst. Puede copiar por separado las subcarpetas que falten." "Details in $lst. You can copy the missing subfolders separately."
        log_event "ADB pull de $p PARCIAL: $hay archivos copiados de ${n:-?} visibles para el usuario shell, $sin carpetas sin permiso; $motivo. Detalle en $lst." "ADB_pull" "PARCIAL"
        mark_partial "$EVID_DIR" "$(basename -- "$out")" adb "$rc, $motivo" "$s:$p" "?"
        hash_evidence "$out" DIR "$out.hash.txt" "ADB_pull" PARCIAL
        return 0
    fi
    if [ "$fin" != AMB_FIN ]; then duda="el recuento en el dispositivo no termino (limite de 300 s, CTRL+C o desconexion)"
    elif [ -z "$n" ]; then duda="el dispositivo no tiene find y no se pudieron contar sus archivos"
    elif [ "$nl" -gt 0 ] && [ "$hay" -gt "$n" ]; then duda="hay mas archivos copiados que visibles: adb siguio enlaces simbolicos y el recuento no prueba que este todo"; fi
    if [ -z "$duda" ]; then
        msg_ok "$hay archivos copiados; en el dispositivo se ven $n." "$hay files copied; $n are visible on the device."
        log_event "ADB pull de $p: $hay archivos copiados, $n visibles para el usuario shell, ninguna carpeta sin permiso." "ADB_pull" "EXITO"
    else
        msg_warn "$hay archivos copiados, pero no se ha comprobado si falta alguno: $duda." "$hay files copied, but whether any is missing was not checked (see the journal)."
        log_event "ADB pull de $p: $hay archivos copiados con codigo 0; $duda. NO se ha comprobado si falta alguno." "ADB_pull" "NO_VERIFICADO"
    fi
    hash_evidence "$out" DIR "$out.hash.txt" "ADB_pull" ${duda:+NOVERIF}
    [ -n "$duda" ] && [ -f "$out.hash.txt" ] && { printf '# MOTIVO: %s.\n' "$duda" >> "$out.hash.txt"; seal_track "$out.hash.txt"; }
    return 0
}

adb_bugreport() {
    local s="$1" out rc
    msg_info "El bugreport puede tardar varios minutos." "The bugreport can take several minutes."
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" bugreport.zip)"
    acquire "ADB_bugreport" "$ADBV" "$EVID_DIR/bugreport_errores.log" -- "$ADB" -s "$s" bugreport "$out"; rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
        msg_err "El bugreport no se completó (código $rc)." "The bugreport did not complete (code $rc)."
        log_event "ADB bugreport FALLIDO (codigo $rc)." "ADB_bugreport" "ERROR"
        if [ -s "$out" ]; then
            mark_partial "$EVID_DIR" "$(basename -- "${out%.zip}")" adb "$rc" "$s" "?"
            hash_evidence "$out" FILE "$out.hash.txt" "ADB_bugreport" PARCIAL
        fi
        return 1
    fi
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
