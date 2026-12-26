# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 5: contenedores Docker / Podman.
# Equivalente del modulo Docker de Windows. Recoge metadatos (inspect, logs, diff),
# exporta el sistema de archivos del contenedor y copia rutas concretas.
# "docker exec" crea un proceso DENTRO del contenedor: solo se usa para listar y se avisa.

docker_motor() {
    local d p
    d="$(tool_path docker)"; p="$(tool_path podman)"
    if [ -n "$d" ] && [ -n "$p" ]; then
        preguntar DK_OP "Motor: 1. docker  2. podman [1]: " "Engine: 1. docker  2. podman [1]: " 1
        [ "$DK_OP" = 2 ] && { DK="$p"; return 0; }
        DK="$d"; return 0
    fi
    DK="${d:-$p}"
    [ -n "$DK" ] && return 0
    msg_err "Ni docker ni podman están disponibles." "Neither docker nor podman is available."
    pausa; return 1
}

docker_elegir() {
    # Locales con prefijo __: una local llamada como la variable del llamador (p. ej. "id")
    # la taparia y printf -v escribiria en la local.
    local __v="$1" __c __id
    "$DK" ps -a --format '{{.ID}}  {{.Names}}  {{.Image}}  {{.Status}}' 2>&1
    preguntar __c "ID o nombre del contenedor (0=volver): " "Container ID or name (0=back): "
    [ "$__c" = 0 ] || [ -z "$__c" ] && return 1
    # --type container: "inspect" a secas tambien acepta el nombre de una imagen o de un volumen.
    __id="$("$DK" inspect --type container --format '{{.Id}}' -- "$__c" 2>/dev/null)"
    [ -z "$__id" ] && { msg_err "No existe el contenedor $__c." "Container $__c does not exist."; pausa; return 1; }
    printf -v "$__v" '%s' "$__id"
}

docker_metadatos() {
    local id="$1" b v img
    b="$EVID_DIR/$(prefijo_unico "$EVID_DIR" "${id:0:12}")"
    v="$(tool_version "$DK")"
    # Cada consulta por separado: codigo, hora y duracion REALES en Forensic_Commands.log.
    acquire_salida "Contenedor_inspect" "$v" "${b}_inspect.json" -- "$DK" inspect -- "$id"
    acquire_salida "Contenedor_logs" "$v" "${b}_logs.txt" -- "$DK" logs --timestamps -- "$id"
    acquire_salida "Contenedor_diff" "$v" "${b}_diff.txt" -- "$DK" diff -- "$id"
    acquire_salida "Contenedor_top" "$v" "${b}_procesos.txt" -- "$DK" top -- "$id" || printf 'Contenedor detenido o sin acceso a sus procesos (vease el codigo en Forensic_Commands.log).\n' >> "${b}_procesos.txt"
    img="$("$DK" inspect --format '{{.Image}}' -- "$id" 2>/dev/null)"
    acquire_salida "Contenedor_imagen_inspect" "$v" "${b}_imagen_inspect.json" -- "$DK" image inspect -- "$img"
    log_event "Metadatos del contenedor $id (inspect, logs, diff, procesos, imagen) en $EVID_DIR."
}

# docker_reanudar: quita la pausa que puso docker_exportar. Tambien la llama amb_cierre_senal: cerrar el
# terminal a mitad de una exportacion no puede dejar congelado el contenedor del sistema analizado.
docker_reanudar() {
    local id="${DK_PAUSA_ID:-}"
    [ -n "$id" ] || return 0
    DK_PAUSA_ID=''
    if "$DK" unpause -- "$id" >/dev/null 2>&1; then log_event "Contenedor $id REANUDADO."; return 0; fi
    msg_err "NO se pudo reanudar el contenedor: sigue EN PAUSA. Ejecute: $(basename "$DK") unpause ${id:0:12}" "The container could NOT be resumed: it is still PAUSED. Run: $(basename "$DK") unpause ${id:0:12}"
    log_event "Contenedor $id: unpause FALLO; el contenedor puede seguir EN PAUSA. Hay que reanudarlo a mano." "Exportar_contenedor" "ERROR"
}

docker_exportar() {
    local id="$1" out rc estado
    estado="$("$DK" inspect --format '{{.State.Status}}' -- "$id" 2>/dev/null)"
    if [ "$estado" = running ]; then
        msg_warn "El contenedor está EN EJECUCIÓN: la exportación no es una instantánea consistente." "The container is RUNNING: the export is not a consistent snapshot."
        if confirmar "¿Pausar el contenedor durante la exportación? (docker pause; no lo detiene)" "Pause the container during the export? (docker pause; does not stop it)"; then
            # Se apunta ANTES de pausar: si el terminal se cierra justo ahora, tambien se reanuda.
            DK_PAUSA_ID="$id"
            if "$DK" pause -- "$id" >/dev/null 2>&1; then
                log_event "Contenedor $id PAUSADO (cgroup freezer) para la exportacion."
            else
                DK_PAUSA_ID=''
                msg_warn "No se pudo pausar: la exportación se hace con el contenedor EN EJECUCIÓN." "Could not pause it: the export runs with the container RUNNING."
                log_event "Contenedor $id: no se pudo pausar; se exporta EN EJECUCION (no es una instantanea consistente)." "Exportar_contenedor" "AVISO"
            fi
        fi
    fi
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "${id:0:12}_fs.tar")"
    acquire "Exportar_contenedor" "$(tool_version "$DK")" "$EVID_DIR/exportar_errores.log" -- "$DK" export -o "$out" -- "$id"; rc=$?
    docker_reanudar
    if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
        log_event "Exportacion del contenedor $id FALLIDA (codigo $rc)." "Exportar_contenedor" "ERROR"
        # Un tar a medias (abortado o con error) queda documentado con su testigo.
        [ -e "$out" ] && mark_partial "$EVID_DIR" "$(basename "${out%.*}")" "$(basename "$DK") export" "$rc" "contenedor $id" "?"
        return 1
    fi
    log_event "Exportacion del contenedor $id: $out. Contiene la capa de escritura y las de la imagen; los volumenes montados NO se incluyen (docker export)."
    hash_evidence "$out" FILE "$out.hash.txt" "Exportar_contenedor"
}

docker_copiar() {
    local id="$1" p out rc
    preguntar p "Ruta dentro del contenedor (p. ej. /var/log): " "Path inside the container (e.g. /var/log): "
    [ -z "$p" ] && return 0
    case "$p" in /*) ;; *) msg_err "La ruta debe ser absoluta." "The path must be absolute."; return 0 ;; esac
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "$(sanitize_name "${id:0:12}${p//\//_}")")"
    # docker cp no usa una shell del contenedor: la ruta no se interpreta.
    acquire "Copiar_de_contenedor" "$(tool_version "$DK")" "$EVID_DIR/copiar_errores.log" -- "$DK" cp -a -- "$id:$p" "$out"; rc=$?
    if [ "$rc" -ne 0 ] || [ ! -e "$out" ]; then
        log_event "Copia de $p desde $id FALLIDA (codigo $rc)." "Copiar_de_contenedor" "ERROR"
        [ -e "$out" ] && mark_partial "$EVID_DIR" "$(basename "$out")" "$(basename "$DK") cp" "$rc" "$id:$p" "?"
        return 1
    fi
    if [ -d "$out" ]; then hash_evidence "$out" DIR "$out.hash.txt" "Copiar_de_contenedor"; else hash_evidence "$out" FILE "$out.hash.txt" "Copiar_de_contenedor"; fi
}

docker_listar() {
    local id="$1" p out
    msg_warn "Listar usa '$(basename "$DK") exec': crea un proceso dentro del contenedor (queda en su historial de eventos)." "Listing uses '$(basename "$DK") exec': it creates a process inside the container (recorded in its event history)."
    confirmar "¿Continuar?" "Continue?" || return 0
    preguntar p "Ruta a listar [/]: " "Path to list [/]: " /
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "${id:0:12}_listado.txt")"
    # Sin shell: 'ls' recibe la ruta como argumento; no se interpreta nada.
    acquire "Listar_contenedor" "$(tool_version "$DK")" "-" -- sh -c '"$1" exec -- "$2" ls -la --full-time -- "$3" > "$4" 2>&1' sh "$DK" "$id" "$p" "$out"
    seal_track "$out"; cat -- "$out"
}

modulo_docker() {
    local op id dest
    requiere_root || return 0
    docker_motor || return 0
    titulo "CONTENEDORES ($(basename "$DK"))" "CONTAINERS ($(basename "$DK"))"
    docker_elegir id || return 0
    pedir_destino dest "$DEFAULT_DEST" "Contenedor" "-" "" || return 0
    abrir_evidencia "$dest" "Contenedor_${id:0:12}" || return 0
    docker_metadatos "$id"
    while :; do
        ACQ_ABORTED=0
        printf '1. %s\n2. %s\n3. %s\n0. %s\n' "$(T 'Exportar el sistema de archivos (tar)' 'Export the filesystem (tar)')" \
            "$(T 'Copiar una ruta del contenedor' 'Copy a path from the container')" "$(T 'Listar una carpeta (exec ls)' 'List a folder (exec ls)')" "$(T 'Terminar' 'Finish')"
        preguntar op "Selecciona una opción: " "Select an option: "
        case "$op" in 1) docker_exportar "$id" ;; 2) docker_copiar "$id" ;; 3) docker_listar "$id" ;; *) break ;; esac
        [ -n "${AMB_EOF:-}" ] && break
        # Abortada por el operador: no se sigue adquiriendo de este contenedor.
        if [ "${ACQ_ABORTED:-0}" = 1 ]; then
            log_event "Contenedor $id: operacion ABORTADA por el operador; se cierra la evidencia." "Contenedor" "ABORTADO"; break
        fi
    done
    hash_evidence "$EVID_DIR" DIR "$EVID_DIR/Contenedor_hashes_$(utcnow COMPACT).txt" "Contenedor"
    pausa; cerrar_evidencia "Contenedor ${id:0:12}"
}
