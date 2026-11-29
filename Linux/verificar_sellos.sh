#!/usr/bin/env bash
# AMBARDFIR Linux v3.1 - Verificacion de los sellos encadenados de los registros.
# Uso:     verificar_sellos.sh <carpeta Logs> [PREFIJO_ANTIGUO=PREFIJO_NUEVO]
# Ejemplo: verificar_sellos.sh /media/usb/Evidencias/CASO-01/Logs "/mnt/evid/=/media/usb/"
#          Sellos hechos en Windows:  verificar_sellos.sh /mnt/f/Evidencias/CASO-01/Logs 'F:\=/mnt/f/'
# Solo LEE. Codigo de salida: 0 correcto, 1 incidencias, 2 sin sellos o uso incorrecto.
# Mismo formato que Windows\Verificar-Sellos.bat: los sellos de un sistema se verifican en el otro.
if [ -z "${BASH_VERSION:-}" ] || [ "${BASH_VERSINFO[0]:-0}" -lt 4 ]; then
    echo "Necesita bash 4 o posterior. / Needs bash 4 or later." >&2; exit 2
fi
if [ $# -lt 1 ] || [ -z "$1" ]; then
    echo "Uso: $0 <carpeta Logs> [PREFIJO_ANTIGUO=PREFIJO_NUEVO]" >&2; exit 2
fi
R="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lib/comun.sh
. "$R/lib/comun.sh"
# shellcheck source=lib/sello.sh
. "$R/lib/sello.sh"
d="${1%/}"; [ -z "$d" ] && d=/
f="$(amb_faltan "grep head stat sha256sum cut")"
[ -n "$f" ] && { echo "Faltan utilidades: $f. / Missing utilities: $f." >&2; exit 2; }
seal_verify "$d" "${2:-}"
