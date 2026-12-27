#!/usr/bin/env bash
# AMBARDFIR Linux v3.1 - Verificacion de los sellos encadenados de los registros.
# Uso:     verificar_sellos.sh <carpeta Logs> [PREFIJO_ANTIGUO=PREFIJO_NUEVO] [--esperado <hash>]
# Ejemplo: verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs "/mnt/evid/=/media/usb/"
#          Sellos hechos en Windows:  verificar_sellos.sh /mnt/f/Evidencias/CASO-01/Logs 'F:\=/mnt/f/'
#          Con el hash anotado en el formulario de custodia:
#          verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs --esperado <64 hex>
# --esperado: ademas de la cadena, compara el hash del ULTIMO sello con el anotado fuera del
# equipo; si no coincide (sellos finales eliminados o cadena regenerada) el resultado es 1.
# Solo LEE. Codigo de salida: 0 correcto, 1 incidencias, 2 sin sellos o uso incorrecto.
# Mismo formato que Windows\Verificar-Sellos.bat: los sellos de un sistema se verifican en el otro.
if [ -z "${BASH_VERSION:-}" ] || [ "${BASH_VERSINFO[0]:-0}" -lt 4 ]; then
    echo "Necesita bash 4 o posterior. / Needs bash 4 or later." >&2; exit 2
fi
uso() { echo "Uso: $0 <carpeta Logs> [PREFIJO_ANTIGUO=PREFIJO_NUEVO] [--esperado <hash del ultimo sello>]" >&2; exit 2; }
pos=(); esperado=''
while [ $# -gt 0 ]; do
    case "$1" in
        --esperado) [ $# -ge 2 ] || uso; esperado="$(printf '%s' "$2" | tr 'A-F' 'a-f')"; shift 2 ;;
        --esperado=*) esperado="$(printf '%s' "${1#--esperado=}" | tr 'A-F' 'a-f')"; shift ;;
        *) pos+=("$1"); shift ;;
    esac
done
set -- "${pos[@]+"${pos[@]}"}"
if [ $# -lt 1 ] || [ $# -gt 2 ] || [ -z "$1" ]; then uso; fi
if [ -n "$esperado" ] && ! [[ "$esperado" =~ ^[0-9a-f]{64}$ ]]; then
    echo "--esperado: el hash debe tener 64 caracteres hexadecimales. / must be 64 hex characters." >&2; exit 2
fi
R="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lib/comun.sh
. "$R/lib/comun.sh"
# shellcheck source=lib/sello.sh
. "$R/lib/sello.sh"
d="${1%/}"; [ -z "$d" ] && d=/
f="$(amb_faltan "grep head stat sha256sum cut")"
[ -n "$f" ] && { echo "Faltan utilidades: $f. / Missing utilities: $f." >&2; exit 2; }
SV_ULTIMO=''
seal_verify "$d" "${2:-}"; rc=$?
if [ -n "$esperado" ] && [ "$rc" -ne 2 ]; then
    if [ "$SV_ULTIMO" = "$esperado" ]; then
        printf 'HASH ESPERADO: COINCIDE - el ultimo sello es el anotado en el formulario de cadena de custodia.\n'
    else
        printf '[FALLO] HASH ESPERADO: NO COINCIDE - anotado %s, ultimo sello %s. Se han eliminado sellos finales o se ha regenerado la cadena.\n' "$esperado" "$SV_ULTIMO"
        rc=1
    fi
fi
exit "$rc"
