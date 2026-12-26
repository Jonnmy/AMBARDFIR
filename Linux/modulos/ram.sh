# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 1: volcado de memoria RAM (AVML o LiME).
# Equivalente de DumpIt/WinPmem en Windows.
#  - AVML (Microsoft, MIT): binario estatico, sin modulo de kernel; lee /proc/kcore,
#    /dev/crash o /dev/mem. Formato de salida LiME.
#  - LiME (GPL-2.0): modulo de kernel compilado para ESE kernel exacto
#    (herramientas/lime/lime-$(uname -r).ko). Formato lime o raw.
# El volcado de un sistema vivo es inconsistente por construccion (smear): se declara.

ram_info_sistema() {
    # Metadatos que permiten interpretar el volcado (perfil de Volatility, rangos fisicos).
    {
        printf 'Volcado de memoria - metadatos del sistema (UTC %s)\n' "$(utcnow)"
        printf 'Equipo: %s\nKernel: %s\n' "$(amb_host)" "$(uname -a)"
        printf 'Boot ID: %s\n' "$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
        printf 'Uptime (s): %s\n' "$(cut -d' ' -f1 /proc/uptime 2>/dev/null)"
        grep -E '^(MemTotal|MemFree|SwapTotal)' /proc/meminfo 2>/dev/null
        printf '\nRangos de memoria fisica (System RAM, /proc/iomem):\n'
        grep -i 'System RAM' /proc/iomem 2>/dev/null
        printf '\nNOTA: memoria de un sistema EN EJECUCION. El volcado no es una instantanea atomica\n'
        printf '(smear): distintas paginas reflejan instantes distintos dentro de la ventana de captura.\n'
    }
}

modulo_ram() {
    local op tool bin ver ko dest name out rc mem fmt tam
    requiere_root || return 0
    titulo "VOLCADO DE MEMORIA RAM" "RAM MEMORY DUMP"
    printf '1. AVML %s\n2. LiME %s\n0. %s\n' "$(T '(recomendado, sin módulo de kernel)' '(recommended, no kernel module)')" "$(T '(módulo de kernel para este kernel exacto)' '(kernel module for this exact kernel)')" "$(T 'Volver' 'Back')"
    preguntar op "Selecciona una opción: " "Select an option: "
    case "$op" in
        1) tool=AVML; bin="$(tool_path avml)"; fmt=lime ;;
        2) tool=LiME; bin="$(tool_path insmod)"; fmt=lime
           ko="$AMB_TOOLS/lime/lime-$(uname -r).ko"
           [ -f "$ko" ] || ko="$(find "$AMB_TOOLS/lime" -maxdepth 1 -name "lime*$(uname -r)*.ko" 2>/dev/null | head -n1)" ;;
        *) return 0 ;;
    esac
    if [ -z "$bin" ] || { [ "$tool" = LiME ] && [ ! -f "${ko:-}" ]; }; then
        msg_err "$tool no está disponible." "$tool is not available."
        [ "$tool" = AVML ] && msg_info "Coloque el binario estático avml en Linux/herramientas/bin (https://github.com/microsoft/avml/releases)." "Place the static avml binary in Linux/herramientas/bin (https://github.com/microsoft/avml/releases)."
        [ "$tool" = LiME ] && msg_info "Compile LiME para el kernel $(uname -r) y deje el .ko en Linux/herramientas/lime/." "Build LiME for kernel $(uname -r) and put the .ko in Linux/herramientas/lime/."
        log_event "Volcado de RAM: $tool no disponible en este equipo."
        pausa; return 0
    fi
    # Mismo disco que la raiz del sistema analizado: se AVISA (no se bloquea: en un
    # triaje urgente puede no haber otro medio) y la decision queda en el diario.
    pedir_destino dest "$DEFAULT_DEST" "Volcado de RAM" AVISAR "/" || return 0
    abrir_evidencia "$dest" "Volcado" || return 0
    while :; do
        name="$(prefijo_unico "$EVID_DIR" memdump).$fmt"
        preguntar name "Nombre del archivo [$name]: " "File name [$name]: " "$name"
        name="$(sanitize_filename "$name")"
        # Libre para todo el grupo: volcado, <nombre>_sistema.txt y logs.
        if [ "$(prefijo_unico "$EVID_DIR" "${name%.*}")" != "${name%.*}" ]; then
            msg_err "Ya hay un volcado con ese nombre en $EVID_DIR: no se sobrescribe una evidencia." "There is already a dump with that name in $EVID_DIR: evidence is never overwritten."
            [ -n "${AMB_EOF:-}" ] && return 0; continue
        fi
        break
    done
    out="$EVID_DIR/$name"
    # LiME recibe la ruta como parametro del modulo (path=...). El kernel corta el parametro en
    # el primer espacio salvo que vaya entre comillas dobles: se pasa path="<ruta>". Una ruta
    # con comillas dobles no se puede pasar asi y se rechaza.
    if [ "$tool" = LiME ]; then
        case "$out" in
            *'"'*)
                msg_err "La ruta $out contiene comillas dobles: LiME no puede recibirla como parámetro del módulo. Use otro destino." "The path $out contains double quotes: LiME cannot receive it as a module parameter. Use another destination."
                log_event "Volcado de RAM con LiME rechazado: la ruta $out contiene comillas dobles, que el analizador de parametros del kernel no admite."
                EVID_DIR=''; pausa; return 0 ;;
        esac
    fi
    # printf y no print: el mawk antiguo escribe 1.6e+10 y la comparacion con el volcado no valdria.
    mem="$(awk '/^MemTotal:/{printf "%.0f", $2*1024}' /proc/meminfo 2>/dev/null)"
    check_free_space "$EVID_DIR" "${mem:-0}" "Volcado de RAM" || { EVID_DIR=''; return 0; }
    ram_info_sistema > "$EVID_DIR/${name%.*}_sistema.txt"; seal_track "$EVID_DIR/${name%.*}_sistema.txt"
    log_event "Volcado de RAM con $tool hacia $out. Sistema EN EJECUCION: el volcado no es atomico (smear)."
    if [ "$tool" = AVML ]; then
        ver="$(tool_version "$bin")"
        # Las versiones recientes de AVML usan el subcomando "acquire" (probado con 0.21.0);
        # las antiguas reciben el archivo directamente. Se detecta en la ayuda de la herramienta.
        if timeout 10 "$bin" --help 2>&1 | grep -qE '^[[:space:]]+acquire[[:space:]]'; then
            acquire "Volcado_RAM_AVML" "avml $ver" "$EVID_DIR/${name%.*}_errores.log" -- "$bin" acquire "$out"; rc=$?
        else
            acquire "Volcado_RAM_AVML" "avml $ver" "$EVID_DIR/${name%.*}_errores.log" -- "$bin" "$out"; rc=$?
        fi
    else
        ver="LiME $(basename "$ko") (sha256 $(sha256sum -- "$ko" | cut -c1-16)...)"
        if lsmod 2>/dev/null | grep -q '^lime '; then
            msg_warn "Ya hay un módulo lime cargado; se descarga antes de empezar." "A lime module is already loaded; unloading it first."
            if rmmod lime 2>/dev/null; then
                log_event "Habia un modulo lime cargado antes del volcado: descargado (rmmod lime, codigo 0)."
            else
                log_event "Habia un modulo lime cargado antes del volcado y rmmod lime FALLO (codigo $?): la carga del nuevo modulo puede fallar." "Volcado_RAM" "AVISO"
            fi
        fi
        # path="..." entre comillas dobles: el kernel (next_arg) conserva los espacios de la ruta.
        acquire "Volcado_RAM_LiME" "$ver" "$EVID_DIR/${name%.*}_errores.log" -- "$bin" "$ko" "path=\"$out\"" "format=$fmt"; rc=$?
        rmmod lime 2>/dev/null && log_event "Modulo lime descargado tras el volcado."
    fi
    if [ "$rc" -eq 2 ] && [ "${ACQ_ABORTED:-0}" = 1 ]; then
        mark_partial "$EVID_DIR" "${name%.*}" "$tool" "$rc" "memoria fisica" "${mem:-?}"
        pausa; cerrar_evidencia "Volcado de RAM abortado"; return 0
    fi
    if [ ! -s "$out" ]; then
        msg_err "ERROR: $tool terminó pero el volcado está vacío o no existe." "ERROR: $tool finished but the dump is empty or missing."
        [ -f "$out" ] && rm -f -- "$out"
        log_event "Error: $tool termino (codigo $rc) pero el volcado tenia 0 bytes o no existe - acceso a /proc/kcore o /dev/crash denegado, kernel con lockdown o modulo incompatible. Archivo vacio eliminado para no dejar una evidencia falsa." "Volcado_RAM" "ERROR"
        pausa; cerrar_evidencia "Volcado de RAM fallido"; return 0
    fi
    tam="$(stat -c %s -- "$out")"
    if [ "$rc" -eq 0 ] && [ -n "$mem" ] && [ "$tam" -lt "$mem" ]; then
        # Codigo 0 no basta: MemTotal es menor que la RAM fisica, asi que un volcado completo nunca es
        # mas pequeno (disco lleno, tamano maximo de archivo del destino...).
        msg_err "El volcado ($tam bytes) es más pequeño que la memoria del sistema ($mem bytes): está INCOMPLETO." "The dump ($tam bytes) is smaller than the system memory ($mem bytes): it is INCOMPLETE."
        log_event "Volcado de RAM INCOMPLETO aunque $tool devolvio 0: $tam bytes frente a MemTotal $mem bytes." "Volcado_RAM" "PARCIAL"
        mark_partial "$EVID_DIR" "${name%.*}" "$tool" "0, pero el volcado es menor que la memoria del sistema" "memoria fisica" "$mem"
        hash_evidence "$out" FILE "$out.sha256.txt" "Volcado_RAM" PARCIAL
    elif [ "$rc" -ne 0 ]; then
        msg_err "$tool devolvió el código $rc: el volcado puede estar incompleto." "$tool returned code $rc: the dump may be incomplete."
        mark_partial "$EVID_DIR" "${name%.*}" "$tool" "$rc" "memoria fisica" "${mem:-?}"
        hash_evidence "$out" FILE "$out.sha256.txt" "Volcado_RAM" PARCIAL
    else
        msg_ok "Volcado completado: $out ($tam bytes)" "Dump completed: $out ($tam bytes)"
        log_event "Volcado de RAM completado: $out, $tam bytes (MemTotal ${mem:-?} bytes)."
        hash_evidence "$out" FILE "$out.sha256.txt" "Volcado_RAM"
    fi
    RAM_DONE=1
    pausa
    cerrar_evidencia "Volcado de RAM"
}
