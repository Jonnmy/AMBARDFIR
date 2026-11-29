# Herramientas de terceros — AMBARDFIR v3.1

AMBARDFIR orquesta estas herramientas; **no son obra del autor**. El repositorio de código
**no las incluye**: su redistribución pública no está acreditada para varias de ellas (ver la
columna "Redistribución"). El paquete completo local (para el jurado / uso propio) sí las contiene.

La identidad exacta de cada binario usado en la defensa está en
[`MANIFIESTO_HERRAMIENTAS_SHA256.txt`](../MANIFIESTO_HERRAMIENTAS_SHA256.txt) (SHA-256 de los 2 584
archivos de `Windows\Sistema\herramientas\`, calculado el 15/11/2026). Tras colocar las
herramientas, compárelas con ese manifiesto (`Pruebas\Verificar-Herramientas.ps1`). En cada sesión
el framework genera además su propio inventario `Herramientas_SHA256_<fecha>.txt`.

| Herramienta | Versión en el paquete | Ruta esperada | Uso | Redistribución |
|---|---|---|---|---|
| dc3dd | 7.2.646 (Cygwin) | `Adquisicion\Discos\dc3dd\` | Imagen bit a bit con hash | GPL — redistribuible con su licencia |
| dd (GnuWin / chrysocome) | — | `Adquisicion\Discos\dd\` | Imagen bit a bit | GPL (incluye Copying.txt) |
| libewf (ewfacquire, ewfverify…) | — | `Adquisicion\Discos\ewf\` | Imagen E01 | LGPL (incluye COPYING) |
| FTK Imager CLI | 3.1.1 | `Adquisicion\Discos\ftk\` | Imagen E01/raw con `--verify` | Propietaria (Exterro): **no acreditada** |
| DumpIt (Comae / Magnet) | 3.1.0 | `Volcados\RAM\comae\` | Volcado de RAM | Propietaria: **no acreditada** |
| WinPmem mini | rc2 | `Volcados\RAM\winpmem\` | Volcado de RAM | Apache 2.0 (Velocidex) |
| KAPE | 1.3.0.2 | `Triaje\kape\` | Triaje de artefactos | Propietaria (Kroll), uso sujeto a su licencia: **no redistribuir** sin permiso |
| HashMyFiles | 2.50 | `Hashes\HashMyFiles\` | Motor de hash | Freeware NirSoft (redistribución con condiciones de su readme) |
| VBoxManage y librerías | 7.2.8 | `Virtualizacion\VirtualBox\` | VMs VirtualBox | GPLv3 / licencias de Oracle: verificar |
| vmrun / vmware-vdiskmanager (VDDK) | 25.0 / 26.0.0 | `Virtualizacion\VMware\` | VMs VMware | Propietaria (Broadcom/VMware): **no acreditada** |
| qemu-img | 9.2.0 | `Virtualizacion\QEMU\` | Conversión / lectura en caliente | GPLv2 |
| vm2dmp / vmsavedstatedumpprovider | — | `Volcados\Virtual\` | Estado guardado Hyper-V | Microsoft: verificar |
| adb (platform-tools) | — | `platform-tools\` | Android | Términos de Android SDK: verificar |
| 7-Zip (7zr) | 26.01 | `Utilidades\7zip\` | Empaquetado .7z | LGPL |
| Windows Terminal / OpenConsole | 1.24.11321.0 | `Terminal\` | Consola moderna (opcional) | MIT |
| Volatility 3 (fuentes) | develop | `volatility3-develop\` | Análisis posterior (no lo ejecuta el framework) | VSL |

Las versiones provienen de la diapositiva 10 del autor, contrastadas con los binarios por la
auditoría; la columna "Redistribución" es orientativa y **no constituye asesoramiento legal**:
antes de publicar un paquete con binarios, revise la licencia vigente de cada fabricante.

## Firmas digitales (auditoría, prueba T-14)

Del árbol de herramientas: 184 binarios con firma Authenticode válida, 56 sin firma (dc3dd, dd,
ewf*, ftkimager, HashMyFiles, 7zr, vm2dmp…) y 1 con error de verificación (qemu-img: certificado
caducado en 2023). Una firma ausente no implica manipulación, pero por eso es esencial el
manifiesto SHA-256.

## Componentes incluidos pero no utilizados por el framework

- `vdiskmanager\bin\vstor2*.bat/.sys` (driver de montaje de VMware): **nunca se invoca**.
- `comae\*\Bin2Dmp, Dmp2Bin, Hibr2Bin, Z2Dmp, Dmp2Json`, `ewfexport/ewfinfo/ewfverify`: no se invocan.
- `Comae.psm1`, `ComaeRespond.ps1`, `Get-KAPEUpdate.ps1`: no se invocan.
