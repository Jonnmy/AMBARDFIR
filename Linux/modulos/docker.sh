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
    __id="$("$DK" inspect --format '{{.Id}}' -- "$__c" 2>/dev/null)"
    [ -z "$__id" ] && { msg_err "No existe el contenedor $__c." "Container $__c does not exist."; pausa; return 1; }
    printf -v "$__v" '%s' "$__id"
}

docker_metadatos() {
    local id="$1" b
    b="$EVID_DIR/$(prefijo_unico "$EVID_DIR" "${id:0:12}")"
    "$DK" inspect -- "$id" > "${b}_inspect.json" 2>&1
    "$DK" logs --timestamps -- "$id" > "${b}_logs.txt" 2>&1
    "$DK" diff -- "$id" > "${b}_diff.txt" 2>&1
    "$DK" top -- "$id" > "${b}_procesos.txt" 2>&1 || printf 'Contenedor detenido: sin procesos.\n' > "${b}_procesos.txt"
    "$DK" image inspect -- "$("$DK" inspect --format '{{.Image}}' -- "$id")" > "${b}_imagen_inspect.json" 2>&1
    log_cmd "Metadatos_contenedor" "$(tool_version "$DK")" "$DK inspect/logs/diff/top/image inspect $id" "$(utcnow)" "$(utcnow)" 0 0
    log_event "Metadatos del contenedor $id (inspect, logs, diff, procesos, imagen) en $EVID_DIR."
}

docker_exportar() {
    local id="$1" out rc estado
    estado="$("$DK" inspect --format '{{.State.Status}}' -- "$id" 2>/dev/null)"
    if [ "$estado" = running ]; then
        msg_warn "El contenedor está EN EJECUCIÓN: la exportación no es una instantánea consistente." "The container is RUNNING: the export is not a consistent snapshot."
        confirmar "¿Pausar el contenedor durante la exportación? (docker pause; no lo detiene)" "Pause the container during the export? (docker pause; does not stop it)" && {
            "$DK" pause -- "$id" >/dev/null 2>&1 && DK_PAUSADO=1 && log_event "Contenedor $id PAUSADO (cgroup freezer) para la exportacion."; }
    fi
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "${id:0:12}_fs.tar")"
    acquire "Exportar_contenedor" "$(tool_version "$DK")" "$EVID_DIR/exportar_errores.log" -- "$DK" export -o "$out" -- "$id"; rc=$?
    if [ "${DK_PAUSADO:-0}" = 1 ]; then "$DK" unpause -- "$id" >/dev/null 2>&1 && log_event "Contenedor $id REANUDADO."; DK_PAUSADO=0; fi
    if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
        log_event "Exportacion del contenedor $id FALLIDA (codigo $rc)." "Exportar_contenedor" "ERROR"; return 1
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
    [ "$rc" -ne 0 ] || [ ! -e "$out" ] && { log_event "Copia de $p desde $id FALLIDA (codigo $rc)." "Copiar_de_contenedor" "ERROR"; return 1; }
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
        printf '1. %s\n2. %s\n3. %s\n0. %s\n' "$(T 'Exportar el sistema de archivos (tar)' 'Export the filesystem (tar)')" \
            "$(T 'Copiar una ruta del contenedor' 'Copy a path from the container')" "$(T 'Listar una carpeta (exec ls)' 'List a folder (exec ls)')" "$(T 'Terminar' 'Finish')"
        preguntar op "Selecciona una opción: " "Select an option: "
        case "$op" in 1) docker_exportar "$id" ;; 2) docker_copiar "$id" ;; 3) docker_listar "$id" ;; *) break ;; esac
        [ -n "${AMB_EOF:-}" ] && break
    done
    hash_evidence "$EVID_DIR" DIR "$EVID_DIR/Contenedor_hashes_$(utcnow COMPACT).txt" "Contenedor"
    pausa; cerrar_evidencia "Contenedor ${id:0:12}"
}
