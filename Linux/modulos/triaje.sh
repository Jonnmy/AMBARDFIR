# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 2: triaje de artefactos con UAC (Unix-like Artifacts
# Collector, Apache-2.0). Equivalente de KAPE en Windows.
# Coleccion SELECTIVA sobre un sistema EN EJECUCION: no es una imagen.

modulo_triaje() {
    local uac prof op dest rc out ulog nerr i profiles=()
    requiere_root || return 0
    titulo "TRIAJE DE ARTEFACTOS (UAC)" "ARTIFACT TRIAGE (UAC)"
    uac="$(tool_path uac)"
    if [ -z "$uac" ]; then
        msg_err "UAC no está disponible." "UAC is not available."
        msg_info "Descomprima UAC en Linux/herramientas/uac (https://github.com/tclahr/uac/releases)." "Extract UAC into Linux/herramientas/uac (https://github.com/tclahr/uac/releases)."
        log_event "Triaje: UAC no disponible en este equipo."
        pausa; return 0
    fi
    if [ "${RAM_DONE:-0}" != 1 ]; then
        msg_warn "No se ha volcado la RAM en esta sesión: el triaje modifica la memoria (orden de volatilidad, RFC 3227)." "RAM has not been dumped in this session: triage alters memory (order of volatility, RFC 3227)."
        confirmar "¿Continuar con el triaje?" "Continue with triage?" || return 0
        log_event "Triaje: se ejecuta SIN volcado de RAM previo en esta sesion (orden de volatilidad, RFC 3227). Aviso mostrado al operador."
    fi
    while IFS= read -r i; do profiles+=("$(basename "$i" .yaml)"); done < <(find "$(dirname "$uac")/profiles" -maxdepth 1 -name '*.yaml' 2>/dev/null | sort)
    [ "${#profiles[@]}" -eq 0 ] && profiles=(ir_triage full)
    for i in "${!profiles[@]}"; do printf '%d. %s\n' "$((i + 1))" "${profiles[$i]}"; done
    preguntar op "Perfil de UAC [1]: " "UAC profile [1]: " 1
    case "$op" in ''|*[!0-9]*) return 0 ;; esac
    [ "$op" -ge 1 ] && [ "$op" -le "${#profiles[@]}" ] || return 0
    prof="${profiles[$((op - 1))]}"
    # El triaje lee el sistema de archivos raiz: el destino en ese mismo disco se BLOQUEA
    # (misma regla que KAPE en Windows).
    pedir_destino dest "$DEFAULT_DEST" "Triaje UAC" BLOQUEAR "/" || return 0
    abrir_evidencia "$dest" "Triaje" || return 0
    log_event "Triaje UAC sobre SISTEMA EN EJECUCION (perfil $prof). Coleccion SELECTIVA de artefactos, NO una imagen: el contenido refleja distintos instantes dentro de la ventana de ejecucion."
    local antes
    antes="$(find "$EVID_DIR" -maxdepth 1 -name 'uac-*.tar.gz' 2>/dev/null | sort)"
    # UAC exige ejecutarse DESDE su carpeta ("Required files not found" en otro caso, probado con
    # UAC 3.4.0): se entra en ella dentro del propio comando, que queda en el registro.
    local udir uver
    udir="$(dirname "$uac")"
    uver="$(cd -- "$udir" && timeout 10 ./uac -V 2>&1 | head -n1)"
    acquire "Triaje_UAC" "UAC ${uver:-version no interrogable}" "-" -- sh -c 'cd -- "$1" && shift && exec ./uac "$@"' sh "$udir" -p "$prof" "$EVID_DIR"; rc=$?
    # El contenedor de ESTA ejecucion es el que no existia antes (nunca uno anterior).
    out="$(find "$EVID_DIR" -maxdepth 1 -name 'uac-*.tar.gz' 2>/dev/null | sort | grep -vxF -- "$antes" | tail -n1)"
    [ -z "$antes" ] && out="$(find "$EVID_DIR" -maxdepth 1 -name 'uac-*.tar.gz' 2>/dev/null | sort | tail -n1)"
    ulog="${out%.tar.gz}.log"
    if [ "$rc" -eq 2 ] && [ "${ACQ_ABORTED:-0}" = 1 ]; then
        msg_warn "Triaje abortado por el operador." "Triage aborted by the operator."
        [ -n "$out" ] && mark_partial "$EVID_DIR" "$(basename "${out%.tar.gz}")" UAC "$rc" "sistema en ejecucion (perfil $prof)" "?"
        pausa; cerrar_evidencia "Triaje abortado"; return 0
    fi
    if [ -z "$out" ] || [ ! -s "$out" ]; then
        msg_err "UAC no dejó ningún contenedor de salida (código $rc)." "UAC left no output container (code $rc)."
        log_event "Triaje UAC FALLIDO: sin contenedor de salida (codigo $rc)." "Triaje_UAC" "ERROR"
        pausa; cerrar_evidencia "Triaje fallido"; return 0
    fi
    # Igual que con KAPE: el codigo 0 no prueba que se recogiera todo. Se lee el log de
    # UAC; las lineas de error de los colectores se cuentan y se declaran.
    nerr=0; [ -f "$ulog" ] && nerr="$(grep -ciE '\bERROR\b' "$ulog")"
    if [ "$rc" -ne 0 ]; then
        msg_err "UAC terminó con el código $rc." "UAC exited with code $rc."
        log_event "Triaje UAC PARCIAL: codigo $rc. Contenedor $out." "Triaje_UAC" "PARCIAL"
        mark_partial "$EVID_DIR" "$(basename "${out%.tar.gz}")" UAC "$rc" "sistema en ejecucion (perfil $prof)" "?"
        hash_evidence "$out" FILE "$out.sha256.txt" "Triaje_UAC" PARCIAL
    elif [ ! -f "$ulog" ]; then
        log_event "Triaje UAC: no se encontro el log de UAC ($ulog); completitud NO verificada." "Triaje_UAC" "NO_VERIFICADO"
        hash_evidence "$out" FILE "$out.sha256.txt" "Triaje_UAC" NOVERIF
    elif [ "$nerr" -gt 0 ]; then
        msg_warn "Triaje completado CON $nerr líneas de error en el log de UAC: revise $ulog." "Triage completed WITH $nerr error lines in the UAC log: review $ulog."
        log_event "Triaje UAC completado con $nerr lineas de ERROR en su log ($ulog): algunos artefactos pueden faltar." "Triaje_UAC" "PARCIAL"
        hash_evidence "$out" FILE "$out.sha256.txt" "Triaje_UAC" PARCIAL
    else
        msg_ok "Triaje completado: $out" "Triage completed: $out"
        log_event "Triaje UAC completado sin errores en su log: $out ($(stat -c %s -- "$out") bytes)." "Triaje_UAC" "EXITO"
        hash_evidence "$out" FILE "$out.sha256.txt" "Triaje_UAC"
    fi
    [ -f "$ulog" ] && seal_track "$ulog"
    pausa
    cerrar_evidencia "Triaje UAC"
}
