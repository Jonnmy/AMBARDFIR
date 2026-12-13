# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 4: maquinas virtuales.
#  1. KVM/QEMU (libvirt): volcado de memoria de una VM en ejecucion (virsh dump --memory-only).
#  2. KVM/QEMU (libvirt): definicion XML y copia de sus discos.
#  3. Conversion de un disco virtual (qcow2/vmdk/vdi/vhdx) a RAW con qemu-img o VBoxManage.
#  4. Copia verificada de los archivos de una VM de cualquier hipervisor (VMware .vmdk/.vmem/
#     .vmss, VirtualBox .vdi/.sav, Hyper-V .vhdx/.vmrs...): hash del origen y de la copia.

# vm_copia_verificada <archivo_origen> <carpeta_destino> <etiqueta>: copia preservando fechas,
# hashea origen y copia con SHA-256 y registra si coinciden. 0 = coinciden.
vm_copia_verificada() {
    local f="$1" d="$2" lab="$3" n out h1 h2 rc
    n="$(nombre_unico "$d" "$(sanitize_filename "$(basename "$f")")")"; out="$d/$n"
    acquire "$lab" "$(tool_version "$(command -v cp)")" "$d/${n}_errores.log" -- cp --preserve=timestamps --sparse=always -- "$f" "$out"; rc=$?
    if [ "$rc" -ne 0 ]; then
        # Copia abortada o fallida: lo que quedo se documenta con un testigo, sin tocarlo.
        [ -e "$out" ] && mark_partial "$d" "${n%.*}" cp "$rc" "$f" "$(stat -c %s -- "$f" 2>/dev/null)"
        return 1
    fi
    h1="$(sha256sum -- "$f" | cut -d' ' -f1)"; h2="$(sha256sum -- "$out" | cut -d' ' -f1)"
    printf '%s  %s (origen)\n%s  %s (copia)\n' "${h1:-NO_CALCULADO}" "$f" "${h2:-NO_CALCULADO}" "$n" > "$out.sha256.txt"; seal_track "$out.sha256.txt"
    if es_sha256 "$h1" && [ "$h1" = "$h2" ]; then
        log_event "$lab: $f copiado a $out; SHA-256 origen = copia ($h1)." "$lab" "EXITO"; return 0
    fi
    if ! es_sha256 "$h1" || ! es_sha256 "$h2"; then
        # Hash interrumpido (CTRL+C) o con error de lectura: la copia queda SIN verificar, que
        # no es lo mismo que "el archivo cambio durante la copia".
        msg_warn "No se pudo calcular el hash de $f o de su copia (interrumpido o error de lectura): copia SIN verificar." "The hash of $f or of its copy could not be computed (interrupted or read error): copy NOT verified."
        log_event "$lab: $f copiado a $out, pero el SHA-256 del origen (${h1:-no calculado}) o de la copia (${h2:-no calculado}) no se pudo calcular (calculo interrumpido o error de lectura). Copia SIN verificar." "$lab" "NO_VERIFICADO"
        return 1
    fi
    msg_err "El hash de la copia de $f NO coincide con el origen (¿VM en ejecución?)." "The hash of the copy of $f does NOT match the source (VM running?)."
    log_event "$lab: SHA-256 de $f ($h1) NO COINCIDE con la copia ($h2). El archivo cambio durante la copia (VM en ejecucion) o hubo error de lectura." "$lab" "PARCIAL"
    return 1
}

vm_elegir_dominio() {
    local __v="$1" vs d
    vs="$(tool_path virsh)"
    [ -z "$vs" ] && { msg_err "virsh no está disponible." "virsh is not available."; pausa; return 1; }
    "$vs" list --all 2>&1
    preguntar d "Nombre de la VM (0=volver): " "VM name (0=back): "
    [ "$d" = 0 ] || [ -z "$d" ] && return 1
    "$vs" dominfo -- "$d" >/dev/null 2>&1 || { msg_err "No existe la VM $d." "VM $d does not exist."; pausa; return 1; }
    printf -v "$__v" '%s' "$d"
}

vm_libvirt_memoria() {
    local dom vs dest out rc estado
    vm_elegir_dominio dom || return 0
    vs="$(tool_path virsh)"
    estado="$("$vs" domstate -- "$dom" 2>/dev/null)"
    [ "$estado" != running ] && { msg_err "La VM no está en ejecución ($estado): no hay memoria que volcar." "The VM is not running ($estado): no memory to dump."; pausa; return 0; }
    pedir_destino dest "$DEFAULT_DEST" "Memoria de VM" "-" "" || return 0
    abrir_evidencia "$dest" "VM_$(sanitize_name "$dom")" || return 0
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "$(sanitize_name "$dom")_memoria.elf")"
    local inf; inf="$EVID_DIR/$(nombre_unico "$EVID_DIR" dominfo.txt)"
    "$vs" dominfo -- "$dom" > "$inf" 2>&1; seal_track "$inf"
    # --live: la VM sigue en ejecucion (sin --live libvirt la pausa durante el volcado).
    acquire "Memoria_VM_virsh" "$(tool_version "$vs")" "$EVID_DIR/memoria_errores.log" -- "$vs" dump --live --memory-only --format elf -- "$dom" "$out"; rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
        log_event "Volcado de memoria de la VM $dom FALLIDO (codigo $rc)." "Memoria_VM" "ERROR"
        [ -f "$out" ] && mark_partial "$EVID_DIR" "$(basename "${out%.*}")" virsh "$rc" "memoria de $dom" "?"
        pausa; cerrar_evidencia "Memoria de VM fallida"; return 0
    fi
    hash_evidence "$out" FILE "$out.hash.txt" "Memoria_VM"
    pausa; cerrar_evidencia "Memoria de VM $dom"
}

vm_libvirt_discos() {
    local dom vs dest f estado n=0 bad=0
    vm_elegir_dominio dom || return 0
    vs="$(tool_path virsh)"
    estado="$("$vs" domstate -- "$dom" 2>/dev/null)"
    if [ "$estado" = running ]; then
        msg_warn "La VM está EN EJECUCIÓN: la copia de sus discos no será consistente." "The VM is RUNNING: copying its disks will not be consistent."
        confirmar "¿Continuar?" "Continue?" || return 0
        log_event "Copia de discos de la VM $dom EN EJECUCION: no es consistente; el hash de origen y copia puede no coincidir."
    fi
    pedir_destino dest "$DEFAULT_DEST" "Discos de VM" "-" "" || return 0
    abrir_evidencia "$dest" "VM_$(sanitize_name "$dom")" || return 0
    local xml lst
    xml="$EVID_DIR/$(nombre_unico "$EVID_DIR" definicion.xml)"; lst="$EVID_DIR/$(nombre_unico "$EVID_DIR" discos.txt)"
    "$vs" dumpxml -- "$dom" > "$xml" 2>&1; seal_track "$xml"
    "$vs" domblklist --details -- "$dom" > "$lst" 2>&1; seal_track "$lst"
    # Filas " file   disk   vda   /ruta con espacios.qcow2": se quitan el sangrado y las tres
    # primeras columnas; la ruta se conserva entera (puede tener espacios).
    while IFS= read -r f; do
        [ -f "$f" ] || { log_event "Disco de $dom no es un archivo local ($f): no se copia."; continue; }
        n=$((n + 1)); vm_copia_verificada "$f" "$EVID_DIR" "Disco_VM" || bad=$((bad + 1))
        [ "${ACQ_ABORTED:-0}" = 1 ] && break
    done < <(awk '$1=="file" && $2=="disk" {sub(/^[ \t]+/, ""); sub(/^[^ \t]+[ \t]+[^ \t]+[ \t]+[^ \t]+[ \t]+/, ""); sub(/[ \t\r]+$/, ""); print}' "$lst")
    log_event "Copia de discos de la VM $dom: $n discos, $bad con hash distinto, error o abortados$([ "${ACQ_ABORTED:-0}" = 1 ] && echo ' (copia ABORTADA por el operador: no se copiaron los discos restantes)')." "Discos_VM" "$([ "$bad" = 0 ] && echo EXITO || echo PARCIAL)"
    pausa; cerrar_evidencia "Discos de VM $dom"
}

vm_convertir() {
    local src dest qi vb out rc vsize='' name
    titulo "CONVERTIR DISCO VIRTUAL A RAW" "CONVERT VIRTUAL DISK TO RAW"
    preguntar src "Archivo de disco virtual (0=volver): " "Virtual disk file (0=back): "
    [ "$src" = 0 ] || [ ! -f "$src" ] && return 0
    qi="$(tool_path qemu-img)"; vb="$(tool_path VBoxManage)"
    [ -z "$qi" ] && [ -z "$vb" ] && { msg_err "Ni qemu-img ni VBoxManage están disponibles." "Neither qemu-img nor VBoxManage is available."; pausa; return 0; }
    [ -n "$qi" ] && vsize="$("$qi" info --output=json -- "$src" 2>/dev/null | awk -F'[:,]' '/"virtual-size"/{gsub(/ /,"",$2); print $2; exit}')"
    while :; do
        pedir_destino dest "$DEFAULT_DEST" "Conversion de disco virtual" AVISAR "$src" || return 0
        check_free_space "$dest" "${vsize:-0}" "Conversion de disco virtual" && break
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    abrir_evidencia "$dest" "VM_conversion" || return 0
    name="$(sanitize_name "$(basename "${src%.*}")")"
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "$name.raw")"
    # El origen solo se lee: se hashea antes para poder demostrar que no cambio.
    sha256sum -- "$src" > "$out.origen.sha256.txt"; seal_track "$out.origen.sha256.txt"
    if [ -n "$qi" ]; then
        "$qi" info -- "$src" > "$out.qemu-img_info.txt" 2>&1; seal_track "$out.qemu-img_info.txt"
        acquire "Conversion_qemu-img" "$(tool_version "$qi")" "$EVID_DIR/conversion_errores.log" -- "$qi" convert -p -O raw -- "$src" "$out"; rc=$?
    else
        acquire "Conversion_VBoxManage" "$(tool_version "$vb")" "$EVID_DIR/conversion_errores.log" -- "$vb" clonemedium disk "$src" "$out" --format RAW; rc=$?
    fi
    if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
        log_event "Conversion de $src FALLIDA (codigo $rc)." "Conversion" "ERROR"
        [ -f "$out" ] && mark_partial "$EVID_DIR" "$(basename "${out%.*}")" conversion "$rc" "$src" "${vsize:-?}"
        pausa; cerrar_evidencia "Conversion fallida"; return 0
    fi
    if sha256sum -c --status -- "$out.origen.sha256.txt" 2>/dev/null; then
        log_event "Conversion: el disco virtual de origen $src no cambio durante la conversion (SHA-256 igual antes y despues)."
    else
        log_event "Conversion: el SHA-256 del disco virtual de origen $src CAMBIO durante la conversion (VM en ejecucion?)." "Conversion" "AVISO"
    fi
    [ -n "$vsize" ] && [ "$(stat -c %s -- "$out")" != "$vsize" ] && log_event "Conversion: tamano RAW $(stat -c %s -- "$out") distinto del tamano virtual $vsize." "Conversion" "AVISO"
    hash_evidence "$out" FILE "$out.hash.txt" "Conversion_RAW"
    pausa; cerrar_evidencia "Conversion de disco virtual"
}

vm_copiar_archivos() {
    local src dest f n=0 bad=0
    titulo "COPIA VERIFICADA DE ARCHIVOS DE UNA VM" "VERIFIED COPY OF VM FILES"
    msg_info "Para VMware, VirtualBox, Hyper-V u otros: carpeta de la VM, preferiblemente APAGADA o suspendida." "For VMware, VirtualBox, Hyper-V or others: VM folder, preferably POWERED OFF or suspended."
    preguntar src "Carpeta de la VM (0=volver): " "VM folder (0=back): "
    [ "$src" = 0 ] || [ ! -d "$src" ] && return 0
    while :; do
        pedir_destino dest "$DEFAULT_DEST" "Archivos de VM" AVISAR "$src" || return 0
        dest_inside_source "$dest" "$src" && { msg_err "El destino está dentro del origen." "The destination is inside the source."; continue; }
        check_free_space "$dest" "$(du -sb -- "$src" 2>/dev/null | cut -f1)" "Archivos de VM" && break
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    abrir_evidencia "$dest" "VM_$(sanitize_name "$(basename "$src")")" || return 0
    while IFS= read -r -d '' f; do
        n=$((n + 1)); vm_copia_verificada "$f" "$EVID_DIR" "Archivo_VM" || bad=$((bad + 1))
        [ "${ACQ_ABORTED:-0}" = 1 ] && break
    done < <(find "$src" -maxdepth 1 -type f -print0)
    log_event "Copia de archivos de VM desde $src: $n archivos, $bad con hash distinto o error." "Archivos_VM" "$([ "$bad" = 0 ] && echo EXITO || echo PARCIAL)"
    pausa; cerrar_evidencia "Archivos de VM"
}

modulo_vm() {
    local op
    requiere_root || return 0
    while :; do
        titulo "MÁQUINAS VIRTUALES" "VIRTUAL MACHINES"
        printf '1. %s\n2. %s\n3. %s\n4. %s\n0. %s\n' \
            "$(T 'KVM/QEMU (libvirt): volcado de memoria de una VM en ejecución' 'KVM/QEMU (libvirt): memory dump of a running VM')" \
            "$(T 'KVM/QEMU (libvirt): definición y copia de discos' 'KVM/QEMU (libvirt): definition and disk copy')" \
            "$(T 'Convertir un disco virtual a RAW (qemu-img / VBoxManage)' 'Convert a virtual disk to RAW (qemu-img / VBoxManage)')" \
            "$(T 'Copia verificada de archivos de una VM (VMware, VirtualBox, Hyper-V...)' 'Verified copy of VM files (VMware, VirtualBox, Hyper-V...)')" "$(T 'Volver' 'Back')"
        preguntar op "Selecciona una opción: " "Select an option: "
        case "$op" in
            1) vm_libvirt_memoria ;; 2) vm_libvirt_discos ;; 3) vm_convertir ;; 4) vm_copiar_archivos ;;
            *) return 0 ;;
        esac
        [ -n "${AMB_EOF:-}" ] && return 0
    done
}
