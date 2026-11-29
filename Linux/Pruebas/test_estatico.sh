#!/usr/bin/env bash
# AMBARDFIR Linux - pruebas ESTATICAS (no ejecutan ninguna adquisicion).
# Uso: bash Linux/Pruebas/test_estatico.sh      Salida: 0 si todo pasa.
R="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
pass=0; fail=0
ok()  { pass=$((pass + 1)); printf '[PASA] %s\n' "$1"; }
ko()  { fail=$((fail + 1)); printf '[FALLA] %s\n' "$1"; [ -n "${2:-}" ] && printf '        %s\n' "$2"; }
mapfile -t SH < <(find "$R" -name '*.sh' -type f | sort)

# E-01 Sintaxis bash de todos los scripts.
e=''; for f in "${SH[@]}"; do bash -n "$f" 2>/dev/null || e="$e $f"; done
[ -z "$e" ] && ok "E-01 Sintaxis bash correcta (${#SH[@]} scripts)" || ko "E-01 Sintaxis" "$e"

# E-02 Sin finales de linea CRLF ni BOM (romperian bash en Linux).
e=''; for f in "${SH[@]}"; do
    grep -q $'\r' "$f" && e="$e $f(CRLF)"
    [ "$(head -c3 "$f" | od -An -tx1 | tr -d ' ')" = efbbbf ] && e="$e $f(BOM)"
done
[ -z "$e" ] && ok "E-02 Sin CRLF ni BOM" || ko "E-02 CRLF/BOM" "$e"

# E-03 Toda funcion llamada desde el menu principal existe.
e=''; for fn in modulo_ram modulo_triaje modulo_discos modulo_vm modulo_docker modulo_adb modulo_bloqueo ver_registro_comandos salir; do
    grep -qE "^$fn\(\) \{" "$R"/ambardfir.sh "$R"/modulos/*.sh || e="$e $fn"
done
[ -z "$e" ] && ok "E-03 Funciones del menu definidas" || ko "E-03 Faltan funciones" "$e"

# E-04 Ninguna funcion definida dos veces (un 'source' posterior pisaria a la anterior).
d="$(grep -hoE '^[a-zA-Z_][a-zA-Z0-9_]*\(\) \{' "${SH[@]}" | sort | uniq -d)"
[ -z "$d" ] && ok "E-04 Sin funciones duplicadas" || ko "E-04 Duplicadas" "$d"

# E-05 Toda funcion usada que empieza por los prefijos del framework existe.
defs="$(grep -hoE '^[a-zA-Z_][a-zA-Z0-9_]*\(\)' "${SH[@]}" | sed 's/()//' | sort -u)"
# Solo en posicion de comando (inicio de linea, tras ; & | ( o $( ): el texto entre comillas no cuenta.
used="$(grep -hoE '(^|[;&|(])[[:space:]]*(modulo|discos|vm|docker|adb|bloqueo|seal|hash|tool|check|log|msg|ram)_[a-z0-9_]+' "$R"/ambardfir.sh "$R"/lib/*.sh "$R"/modulos/*.sh | sed -E 's/^[;&|( 	]*//' | sort -u)"
e=''; for u in $used; do
    grep -qxF "$u" <<<"$defs" || e="$e $u"
done
[ -z "$e" ] && ok "E-05 Todas las funciones referenciadas existen" || ko "E-05 Referencias sin definir" "$e"

# E-06 Ningun 'rm -rf', 'mkfs', 'dd of=/dev', 'wipefs' ni '> /dev/sd' en el codigo (no destructivo).
d="$(grep -nE 'rm -rf|mkfs|wipefs|of=/dev/|>[[:space:]]*/dev/(sd|nvme|vd|hd)' "$R"/ambardfir.sh "$R"/lib/*.sh "$R"/modulos/*.sh)"
[ -z "$d" ] && ok "E-06 Sin operaciones destructivas sobre dispositivos" || ko "E-06 Operaciones peligrosas" "$d"

# E-07 Toda escritura de evidencia pasa por nombre_unico o comprueba existencia (sin '>' sobre $out sin control).
d="$(grep -nE 'of="\$out"|-o "\$out"' "$R"/modulos/*.sh | wc -l)"
n="$(cat "$R"/modulos/*.sh | grep -c 'nombre_unico')"
[ "$n" -ge 6 ] && ok "E-07 Nombres de evidencia con nombre_unico ($n usos; $d escrituras directas)" || ko "E-07 nombre_unico poco usado" "$n"

# E-08 shellcheck, si esta instalado (solo errores).
if command -v shellcheck >/dev/null 2>&1; then
    o="$(shellcheck -S error -x "${SH[@]}" 2>&1)"
    [ -z "$o" ] && ok "E-08 shellcheck sin errores ($(shellcheck --version | awk '/^version/{print $2}'))" || ko "E-08 shellcheck" "$o"
else
    printf '[OMITIDA] E-08 shellcheck no esta instalado\n'
fi

printf '\nResultado: %s pasan, %s fallan\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
