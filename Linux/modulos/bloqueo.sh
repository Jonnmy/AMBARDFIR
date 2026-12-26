# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 7: bloqueo de escritura por software (blockdev --setro).
# Equivalente del Write Blocker de Windows (StorageDevicePolicies). Marca el dispositivo y
# sus particiones como de solo lectura en el kernel. LIMITACIONES (se muestran y registran):
#  - No sustituye a un bloqueador fisico: no protege frente al firmware ni a otro sistema.
#  - Debe aplicarse ANTES de montar: un sistema de archivos ya montado en lectura/escritura
#    puede seguir escribiendo (journal) segun la version del kernel.
#  - No es persistente: se pierde al desconectar el disco o reiniciar.

bloqueo_estado() {
    lsblk -po NAME,RO,SIZE,TYPE,MOUNTPOINT,MODEL -- "$1" 2>/dev/null
}

# bloqueo_lista <dispositivo>: el disco y sus particiones, una por linea. Sin lsblk se sacan de /sys:
# una lista vacia daria por verificado un bloqueo que no se ha puesto.
bloqueo_lista() {
    local l b s
    l="$(lsblk -nrpo NAME -- "$1" 2>/dev/null)"
    if [ -n "$l" ]; then printf '%s\n' "$l"; return 0; fi
    printf '%s\n' "$1"
    b="$(basename -- "$(realpath -- "$1")")"
    for s in "/sys/class/block/$b/$b"*; do [ -e "$s/partition" ] && printf '/dev/%s\n' "$(basename -- "$s")"; done
    return 0
}
bloqueo_aplicar() {
    local dev="$1" modo="$2" p fallo=0 esperado
    if [ "$modo" = ro ]; then esperado=1; else esperado=0; fi
    # Primero el disco y despues cada particion (el kernel guarda el indicador por dispositivo).
    while IFS= read -r p; do
        blockdev "--set$modo" "$p" 2>/dev/null
        if [ "$(blockdev --getro "$p" 2>/dev/null)" = "$esperado" ]; then
            log_event "blockdev --set$modo $p: verificado (--getro = $esperado)." "Write_Blocker" "EXITO"
        else
            fallo=1
            log_event "blockdev --set$modo $p: NO se pudo verificar (--getro distinto de $esperado)." "Write_Blocker" "ERROR"
        fi
    done < <(bloqueo_lista "$dev")
    return "$fallo"
}

modulo_bloqueo() {
    local op dev m
    requiere_root || return 0
    titulo "WRITE BLOCKER (SOFTWARE)" "WRITE BLOCKER (SOFTWARE)"
    lsblk -dpo NAME,RO,SIZE,TYPE,MODEL 2>/dev/null
    msg_warn "Bloqueo por SOFTWARE del kernel: aplíquelo ANTES de montar; no sustituye a un bloqueador físico." "Kernel SOFTWARE block: apply it BEFORE mounting; it does not replace a hardware blocker."
    preguntar dev "Dispositivo (p. ej. /dev/sdb; 0=volver): " "Device (e.g. /dev/sdb; 0=back): "
    [ "$dev" = 0 ] || [ -z "$dev" ] && return 0
    [ -b "$dev" ] || { msg_err "$dev no es un dispositivo de bloque." "$dev is not a block device."; pausa; return 0; }
    bloqueo_estado "$dev"
    printf '1. %s\n2. %s\n0. %s\n' "$(T 'Activar SOLO LECTURA' 'Enable READ-ONLY')" "$(T 'Desactivar (lectura/escritura)' 'Disable (read/write)')" "$(T 'Volver' 'Back')"
    preguntar op "Selecciona una opción: " "Select an option: "
    case "$op" in
        1)
            m="$(lsblk -nrpo MOUNTPOINT -- "$dev" 2>/dev/null | grep -v '^$')"
            if [ -n "$m" ]; then
                msg_warn "Hay sistemas de archivos MONTADOS en $dev: el bloqueo no garantiza que dejen de escribir." "There are MOUNTED filesystems on $dev: the block does not guarantee they stop writing."
                log_event "Write Blocker sobre $dev con sistemas de archivos montados [$(printf '%s' "$m" | tr '\n' ';')]: el bloqueo por software no garantiza que dejen de escribir."
                # Bloquear el disco de un sistema en marcha le provoca errores de escritura: se confirma.
                if ! confirmar "Bloquear un disco en uso puede provocar errores en ese sistema. ¿Continuar?" "Blocking a disk in use may cause errors on that system. Continue?"; then
                    log_event "Write Blocker sobre $dev: el operador NO continuo (sistemas de archivos montados). No se ha cambiado nada."
                    return 0
                fi
            fi
            if bloqueo_aplicar "$dev" ro; then
                msg_ok "$dev y sus particiones en SOLO LECTURA (verificado con blockdev --getro)." "$dev and its partitions are READ-ONLY (verified with blockdev --getro)."
            else
                msg_err "No se pudo verificar el bloqueo en todos los dispositivos." "Could not verify the block on every device."
            fi ;;
        2)
            confirmar "¿Quitar la protección contra escritura de $dev?" "Remove write protection from $dev?" || return 0
            if bloqueo_aplicar "$dev" rw; then
                msg_ok "$dev en lectura/escritura." "$dev is read/write."
            else
                msg_err "No se pudo verificar el cambio." "Could not verify the change."
            fi ;;
        *) return 0 ;;
    esac
    bloqueo_estado "$dev"
    sellar "Write Blocker $dev"
    pausa
}
