# Herramientas de AMBARDFIR Linux

Esta carpeta es el **medio del examinador**. AMBARDFIR busca cada herramienta primero aquí y solo después en el
sistema analizado. Si la toma del sistema analizado, lo indica en el inventario de la sesión con el origen
`SISTEMA ANALIZADO`, porque un binario del equipo investigado puede estar manipulado.

No se distribuye ningún binario de terceros en el proyecto: cada examinador los obtiene de su fuente oficial,
comprueba su hash y los coloca aquí. `.gitignore` excluye todo excepto este README.

```
Linux/herramientas/
├── bin/          binarios (estáticos si es posible): avml, dc3dd, dcfldd, ewfacquire,
│                 ewfverify, ewfinfo, rsync, sha256sum, qemu-img, adb...
├── uac/          UAC descomprimido (debe existir herramientas/uac/uac y uac/profiles/)
└── lime/         módulos LiME compilados: lime-<uname -r>.ko
```

| Herramienta | Uso en AMBARDFIR | Fuente oficial | Licencia |
|---|---|---|---|
| AVML | Volcado de RAM sin módulo de kernel (módulo 1) | https://github.com/microsoft/avml/releases | MIT |
| LiME | Volcado de RAM con módulo de kernel (módulo 1) | https://github.com/jtsylve/LiME (antes en `504ensicsLabs/LiME`) | GPL-2.0 |
| UAC | Triaje de artefactos (módulo 2) | https://github.com/tclahr/uac/releases | Apache-2.0 |
| dc3dd | Imagen RAW con hash al vuelo (módulo 3) | paquete `dc3dd` de la distribución | GPL |
| dcfldd | Imagen RAW con hash al vuelo (módulo 3) | paquete `dcfldd` de la distribución | GPL |
| ewfacquire / ewfverify / ewfinfo | Imagen E01 y su verificación (módulo 3) | paquete `ewf-tools` (libewf) | LGPL-3.0 |
| rsync | Copia lógica (módulo 3); sin rsync se usa `tar` | paquete `rsync` | GPL-3.0 |
| cryptsetup / blkid | Comprobación de cifrado (módulo 3) | paquetes `cryptsetup`, `util-linux` | GPL |
| qemu-img | Conversión de discos virtuales a RAW (módulo 4) | paquete `qemu-utils` / `qemu-img` | GPL-2.0 |
| virsh | Memoria y discos de VMs KVM/QEMU (módulo 4) | paquete `libvirt-clients` | LGPL-2.1 |
| VBoxManage | Conversión de discos VirtualBox (módulo 4) | VirtualBox | GPL-3.0 |
| docker / podman | Contenedores (módulo 5) | motor instalado en el equipo | Apache-2.0 |
| adb | Android (módulo 6) | Android SDK platform-tools | Apache-2.0 |

Las licencias indicadas son las que publica cada proyecto. Compruébalas en su fuente antes de redistribuir nada.

## Preparación recomendada

1. Descarga cada herramienta en un equipo de confianza, comprueba el hash que publica el proyecto (por ejemplo, UAC
   publica `uac-X.Y.Z.tar.gz.sha256`) y apunta la versión.
2. Para AVML, usa el binario `avml`, que es estático y funciona en cualquier distribución x86_64.
3. Para LiME, compila el módulo para el kernel **exacto** del equipo que vas a examinar (`uname -r`). Un módulo de
   otro kernel no carga. Usa las cabeceras de la distribución (`linux-headers-$(uname -r)` o `kernel-devel`), que
   traen el `Module.symvers` del kernel. Si el kernel usa `CONFIG_MODVERSIONS` y el árbol de compilación no trae
   ese archivo, o se compila con otro GCC, las CRC de los símbolos no coinciden y el kernel rechaza el módulo
   (`disagrees about version of symbol module_layout`). AMBARDFIR lo registra como ERROR, sin archivo.
4. Da permiso de ejecución a lo que hayas puesto en `bin/` y a `uac/uac` (`chmod +x`). Sin él, AMBARDFIR no lo usa
   y busca la herramienta en el sistema analizado.
5. Al arrancar, AMBARDFIR genera `Logs/Herramientas_SHA256_<UTC>.txt` con la ruta, el origen, la versión y el
   SHA-256 de cada herramienta y del propio código. Compáralo con lo que apuntaste en el paso 1. Del módulo de
   LiME sale, como versión, el kernel para el que se compiló.

## Probado

En las pruebas reales del proyecto (`docs/INFORME_PRUEBAS.md`, apartado Linux) se usaron AVML 0.21.0, UAC 3.4.0 y
los paquetes de Debian 13: dc3dd 7.3.1-3 (se identifica como 7.2.646), dcfldd 1.9.2, ewf-tools 20140816,
rsync 3.5.0, qemu-utils 10.0.13 y cryptsetup 2.7.5. También se probaron LiME (rama master, compilado para el kernel 6.18.58.1 de WSL), libvirt 11.3.0
con qemu-system-x86 10.0.13, docker.io 26.1.5, podman 5.4.2 y adb 1.0.41 contra el emulador de Android. Cualquier
otra versión no está probada.
