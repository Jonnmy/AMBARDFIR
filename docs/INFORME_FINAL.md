# Informe final de la auditoría (v3.0 a v3.1)

Proyecto de grado del Tecnólogo en Informática Forense (ITLA). Autor: Euclides Junior Ángeles
Alcántara.

Fechas: auditoría, 15/11/2026; pruebas reales y sus arreglos, 25–28/11/2026; fusión con mi
repositorio y versión para Linux, 29/11/2026.

En todo el informe uso estas palabras con un sentido concreto:
- **Inspeccionado:** leído y analizado.
- **Probado:** se ejecutó una prueba y el resultado quedó registrado.
- **Corregido:** cambio en el código con la marca `[v3.1 - AUD <ID>]`.
- **No verificable:** no se pudo ejecutar en este entorno.

## 1. Resumen

AMBARDFIR es un menú de consola (Batch + PowerShell) que lanza herramientas forenses de terceros
para Windows, VMs, Docker y Android. El código de la v3.0 ya estaba bastante maduro: avisaba de sus
limitaciones, apuntaba las decisiones del examinador y no daba por buena una imagen de disco sin
motivo. No salió ningún defecto crítico. Lo que sí salió:

- defectos altos: evidencia que se podía sobrescribir o atribuir mal, inyección de código por
  nombres de archivo, robocopy colgado y unos "logs encadenados" que se anunciaban pero no existían;
- defectos medios de seguridad, trazabilidad y tiempos;
- cosas que decían las diapositivas y el código no hacía.

Todo lo importante se arregló y se probó: 5/5 pruebas estáticas y 39/39 funcionales, y esas mismas
pruebas fallan con el código original. Después, con permisos de administrador y con mi
autorización, se hicieron adquisiciones reales en mi equipo (RAM de 32 GB, USB de 62 GB, bloqueo de
escritura, E01, copia lógica, KAPE y dos discos virtuales de prueba). Salieron 8 defectos que las
pruebas aisladas no podían ver (RR-01…RR-08). Entre ellos, KAPE daba éxito sin haber copiado nada y
la protección contra sobrescritura fallaba si el destino era la raíz de una unidad. Se arreglaron
todos y se repitieron en real (apartado 12 e [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md), apartado 5).
Lo que queda está en [LIMITACIONES.md](LIMITACIONES.md).

El 12 y 13/12/2026 volví a revisar las dos versiones y salieron defectos nuevos. Los dos más
serios estaban en Linux: con un espacio en la ruta, LiME dejaba el volcado en otro sitio, y un
destino en LVM sobre el disco de origen no se bloqueaba. En Windows salieron, entre otros, nombres
con `%` que cambiaban la ruta, un destino `\\localhost\C$` que no se bloqueaba y un "finalizado
correctamente" con la imagen incompleta. Los arreglé todos y los probé con datos sintéticos
([INFORME_AUDITORIA.md](INFORME_AUDITORIA.md), apartado «Auditoría integral»).

El 29/11/2026, revisando mi repositorio de GitHub, se vio que tenía arreglos míos posteriores a la
versión auditada: `cmd /d`, el bloqueo de KAPE sobre el volumen de origen, el ConsoleLog de KAPE
junto a la evidencia, la limpieza de nombres en Docker/ADB/VirtualBox y los textos en inglés, entre
otros. Se fusionaron con la v3.1. Donde las dos versiones arreglaban lo mismo me quedé con la de la
v3.1, que ya estaba probada. Después de la fusión: 5/5 estáticas, 39/39 funcionales y cuatro pruebas
reales (INFORME_PRUEBAS, apartado 5.2). El detalle está en el CHANGELOG.

Ese mismo día añadí la versión para Linux (`Linux/`, [LINUX.md](LINUX.md)). Hace lo mismo con las
herramientas de Linux (AVML/LiME, UAC, dc3dd/dcfldd/ewfacquire, rsync, blockdev…) y sus sellos son
compatibles con los de Windows. La probé en WSL 2 con dispositivos loop, un disco SCSI (VHDX de
prueba), una VM KVM, contenedores docker y podman y el emulador de Android, todo de prueba:
- pruebas estáticas (8/8, con shellcheck) y funcionales (32/32) en 24 de las 25 distribuciones del
  catálogo de WSL. En Fedora, cuya imagen no trae `awk`, también se comprobó que sin él AMBARDFIR no
  arranca;
- 7/7 de compatibilidad de sellos con Windows;
- 4/4 de CTRL+C real desde un terminal en las 24 distribuciones. Como control, una copia sin
  aislamiento dio 0/4 en tres de ellas (Debian, Fedora 44 y Oracle Linux 7.9);
- 104 comprobaciones reales en Debian 13, agrupadas en unas cuarenta pruebas (RAM con AVML y LiME, triaje, discos, cifrado, VMs, contenedores
  con docker y podman, Android y bloqueo de escritura) y una tanda en Oracle Linux 7.9.

Esas pruebas encontraron diez defectos, que ya están arreglados (INFORME_PRUEBAS, apartado 6). No
se probaron VBoxManage, un teléfono físico ni Linux en un equipo físico.

## 2. Cómo funcionaba la v3.0

`AMBARDFIR.bat` sigue estos pasos:

1. Comprueba que no haya un `!` en la ruta (v3.1).
2. Fija el PATH y la página de códigos UTF-8.
3. Comprueba si es administrador y, si no, pide permisos con UAC.
4. Se relanza en OpenConsole (opcional) y luego con `launch_noctrlc.ps1`, que aísla CTRL+C.
5. Elección de idioma.
6. `:STARTUP_SCREEN`: revisa qué hay en el equipo y pide caso, evidencia y examinador.
7. `:CASE_REPO` crea `Evidencias\<CASO>\<EVIDENCIA>` y `Logs\`.
8. Menú principal con 9 módulos.

Cada herramienta externa se lanza así:

1. El módulo escribe el comando en un archivo temporal.
2. `:ACQUIRE` lanza `forensic_wrapper.ps1`, que ejecuta la herramienta aislada de CTRL+C, devuelve
   0/1/2 y escribe el código real en `.rc`.
3. `:LOG_CMD` lo apunta en `Forensic_Commands.log`.
4. `:ACQ_JOURNAL` escribe el cierre en `Forensic_Journal.log`.
5. `:HASH_EVIDENCE` calcula el hash con HashMyFiles, el único motor que se admite.
6. En la v3.1, `:JOURNAL_SEAL` hace el sello.

Los errores se manejan con códigos normalizados, comprobando las entradas y avisando cuando falta
PowerShell o WMIC y hay que funcionar con menos.

## 3. Archivos y módulos

| Componente | Tamaño | Para qué |
|---|---|---|
| `Windows\AMBARDFIR.bat` | ~19 600 líneas, 736 etiquetas (v3.1.3) | El programa principal |
| `Sistema\lib\forensic_wrapper.ps1`, `launch_noctrlc.ps1`, `console_font.ps1`, `hv_savedstate_to_raw.ps1` | — | Scripts auxiliares propios |
| `Sistema\lib\source_hash.ps1`, `vm_meta.ps1`, `case_folder.ps1`, `dest_volume.ps1` | nuevos en diciembre de 2026 | Hash del origen, datos de las VMs, carpeta de cada caso y disco real del destino |
| `Sistema\lib\journal_seal.ps1`, `Windows\Verificar-Sellos.bat` | nuevos en la v3.1 | Sellos y su verificación |
| `Utilidades\Listar-DiscosVM.ps1`, `PreAdquisicion-Cifrado.ps1` | — | Lista de discos de VMs y revisión de cifrado (propios) |
| `Sistema\herramientas\` | 2 584 archivos, ~353 MB | Herramientas de terceros ([HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md)) |
| `Logs\`, `ConsoleLog` de KAPE, `Validacion_*.txt`, `HashMyFiles.cfg`, `resultado.txt` | — | Restos de ejecuciones reales con datos personales: fuera de la entrega |
| 4 presentaciones .pptx | — | Material de la defensa. Los originales no se tocaron; las copias corregidas están en `Diapositivas_corregidas_v3.1`, fuera de la entrega de código |

No hay código muerto: ninguna etiqueta queda sin usar (P-02). Sí hay binarios incluidos que nunca
se usan: el driver vstor2, Bin2Dmp/Hibr2Bin y Comae.psm1. (`ewfverify` no se usaba en la v3.0; desde
la v3.1 verifica cada E01, F-10.)

## 4. Parte técnica (Batch y PowerShell)

Lo que estaba bien (inspeccionado):

- uso coherente de la expansión retardada;
- no se usa `%errorlevel%` de forma frágil;
- cada `setlocal` tiene su `endlocal`;
- alternativas con CIM/WMI sin depender de WMIC;
- el wrapper devuelve códigos claros.

Corregido y probado:

- sobrescritura de evidencia (W-01);
- robocopy sin `/R /W` (F-04);
- cálculo de horas y duraciones (W-05, W-09, W-10);
- programas plantados en la carpeta actual (W-02);
- rutas con `!`, paréntesis, `&`, `^` o `'` (S-03, W-11, R-01, W-14);
- `var` en C# 2 (W-17).

## 5. Parte forense

- Lo que ya estaba bien en la v3.0:
  - no deja guardar la imagen en el mismo disco;
  - distingue "transferencia íntegra" de "copia fiel" según si el origen está encendido o apagado;
  - detecta en dc3dd los sectores que se rellenan con ceros;
  - `/NOLYTICS` en DumpIt;
  - apunta los cambios inevitables (driver de RAM, suspender una VM, `docker exec`);
  - inventario de herramientas.
- Lo que se arregló en la v3.1:
  - sobrescritura y atribución de evidencia (W-01, R-F09, R-F08);
  - destino en el volumen de origen: aviso, y bloqueo si está dentro de la carpeta de origen (F-03,
    R-F05);
  - copia a medias marcada como parcial (F-04, R-F06);
  - inventario antes de la primera ejecución, incluido el código propio (W-03, W-04);
  - sellos encadenados de los registros (F-01);
  - comprobación de que el informe de hash cubre todos los archivos (W-18).
- Normas:
  - Ninguna se cumple al completo; AMBARDFIR aplica algunos de sus principios:
  - RFC 3227: orden de volatilidad y no fiarse de los programas del equipo analizado.
  - ISO/IEC 27037 (es una guía, no un requisito certificable): tocar lo mínimo y documentar.
  - NIST SP 800-86: proceso de recolección y conservación de logs.
  - NIST SP 800-101 Rev. 1: el módulo ADB hace extracción lógica (nivel 2).
  - Los números de cláusula que citaba el código no se pudieron comprobar y se quitaron.
- Algo importante para el tribunal: comprobar un hash demuestra que el contenido no cambió desde que
  se calculó. Que el procedimiento no alteró el origen no lo demuestra el hash, sino abrirlo en solo
  lectura donde se puede, el diario y los cambios que quedan apuntados.

## 6. Seguridad

Corregido y probado:

- **S-01:** inyección de PowerShell con el nombre de un VMDK. Se reprodujo en el original.
- **S-20 y S-21:** inyección de comandos dentro del contenedor o del teléfono, que alteraría la
  evidencia.
- **S-02 y R-02:** textos `'…'` sin escapar.
- **W-02:** programas plantados en la carpeta actual. Se reprodujo en el original.
- **W-15 y S-14:** perfil de PowerShell y `cmd.exe` llamado sin ruta.

Pendiente y documentado:

- 56 binarios de terceros sin firma digital. Se compensa con el manifiesto SHA-256.
- No consta que se puedan redistribuir KAPE, FTK Imager, DumpIt y VMware. Por eso la entrega va en
  dos paquetes.

## 7. Compatibilidad

- **Probado:** Windows 11 build 26300 con PowerShell 5.1, sin administrador (pruebas automáticas) y
  como administrador (adquisiciones reales del 25–28/11/2026).
- **Usado por mí:** Windows 10, con los módulos de VMware y Docker, pero con la v3.0 (agosto de 2026,
  capturas de la presentación). La v3.1 se probó con VMware, Hyper-V, VirtualBox y Docker en Windows 11
  el 13/12/2026, y otra vez el 26/12/2026 con los arreglos de la v3.1.2 y la v3.1.3.
- **En teoría, sin probar:** Windows 7 con PowerShell 2.0, que ya no se puede instalar en Windows 11.
  Un análisis estático (prueba P-05) confirma que los scripts pensados para PS 2.0 (sellos, wrapper,
  lanzador) no usan nada de PS 3.0 o posterior. El programa principal solo usa `Get-CimInstance`,
  `Get-FileHash` y los cmdlets de disco después de comprobar la versión o con una alternativa. Dos
  scripts auxiliares necesitan PowerShell 3.0 y 5.0, y lo dicen.
- **No se dice que funcione** en XP, Vista ni Server.

## 8. Documentación

El proyecto original no tenía README ni manuales. La documentación eran 4 presentaciones con cosas
que el código no respaldaba. Las más graves:

- `forensic.sh` y soporte para Linux;
- "cada artefacto se verifica con SHA-256";
- "docker logs/save";
- número de citas presentado como prueba de que algo estaba implementado.

En la v3.1 va toda la documentación en `docs\`, con las referencias comprobadas en las fuentes
originales, y una [fe de erratas](academico/FE_DE_ERRATAS_DIAPOSITIVAS.md). Con ella se hicieron
copias corregidas de tres presentaciones (39 cambios de texto, lista en
`Diapositivas_corregidas_v3.1\CAMBIOS.md`); la cuarta no lo necesitaba.

## 9. Hallazgos por gravedad

| Gravedad | Primera auditoría | Segunda auditoría | Corregidos | Pendientes |
|---|---|---|---|---|
| CRÍTICO | 0 | 0 | — | — |
| ALTO | 5 (W-01, S-01, F-01, F-02, F-04) | 1 (R-01, regresión) | 5 | F-02 (Linux): en su momento se corrigió la documentación; desde el 29/11/2026 existe la versión para Linux |
| MEDIO | ~25 | ~8 | la mayoría | S-04, S-06, F-05…F-08, F-10, F-11, F-13…F-15, F-17 |
| BAJO / INFO | ~25 | ~15 | la mayoría | ver LIMITACIONES |

Cada hallazgo, con su archivo, evidencia, causa, impacto, recomendación y verificación, está en
[INFORME_AUDITORIA.md](INFORME_AUDITORIA.md) y en los anexos A1–A5.

## 10. Arreglos hechos

Están en el [CHANGELOG.md](../CHANGELOG.md). Hay 4 archivos modificados y 6 nuevos, y cada cambio en
el código lleva su código de hallazgo. Los que cambian la adquisición los autoricé yo antes:

- no sobrescribir evidencia;
- robocopy con `/R:1 /W:1`;
- aviso si el destino es el origen;
- bloqueo si el destino está dentro del origen;
- copia parcial también al cortar;
- RAM con error;
- módulos de VM y QEMU sin sobrescribir;
- comprobar que el informe de hash está completo;
- salidas parciales renombradas y espacio libre comprobado antes de QEMU, VMware en caliente y RAM;
- volver a verificar el E01 con ewfverify y comprobar con una sonda que el disco está apagado;
- avisos del orden de volatilidad en KAPE y copia lógica.

El SHA-256 obligatorio no lo autoricé entonces; lo autoricé el 20/12/2026 y ya se calcula siempre.

## 11. Resultados de las pruebas

El detalle está en [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md).

- **v3.1:** 5/5 estáticas, 39/39 funcionales (tras la fusión del 29/11/2026) y el manifiesto de
  herramientas 2 584/2 584.
- **Tras la auditoría integral (13/12/2026):** Windows 5/5 estáticas y 45 de 46 funcionales (F-27
  no se ejecuta porque falta `qemu-img`); Linux 46/46 funcionales y 4/4 de CTRL+C en cinco
  distribuciones; sellos cruzados 7/7.
- **Tras los cambios del 20–21/12/2026:** Windows 5/5 estáticas y 58 de 59 funcionales en el
  repositorio (59 de 59 con `qemu-img` real); Linux 54/54 funcionales y 4/4 de CTRL+C en cinco
  distribuciones; sellos cruzados 9/9. Pruebas reales nuevas: en Linux 14 de 16 aprobadas, una
  fallida y ya arreglada (R2-11) y una sin ejecutar; en Windows, VirtualBox, ADB y la copia lógica
  aprobadas tras arreglar lo que salió, y Docker sin ejecutar.
- **Tras la revisión del 22/12/2026:** Windows 5/5 estáticas y 61 de 62 funcionales en el
  repositorio (62 de 62 con `qemu-img` real); Linux 54/54 y 4/4 en las mismas cinco distribuciones;
  sellos cruzados 9/9.
- **Tras la revisión del 26/12/2026 (v3.1.2):** Windows 5/5 estáticas y 79 de 81 funcionales en el
  repositorio (81 de 81 con las herramientas); Linux 68/68 en Oracle Linux 7.9 y 9.5 bajo WSL 1, y sellos cruzados 9/9. Las
  otras distribuciones y los dispositivos loop no se repitieron. En real, dc3dd, dd, ewfacquire y FTK
  Imager sobre un disco virtual.
- **Tras repetir las VMs, Docker y ADB en real (26/12/2026, v3.1.3):** salieron seis fallos más, ya arreglados.
  Windows 7/7 estáticas y 80 de 82 funcionales (82 de 82 con las herramientas); Linux 68/68 y 5/5 de
  CTRL+C en Debian, Ubuntu, Oracle Linux 7.9, Fedora y Arch, en WSL 2; sellos cruzados 9/9.
- **Con el original:** fallan P-04, P-05 (cuatro `var` de C#), F-01…F-06, F-08, F-09 (se reprodujo
  el secuestro), F-11 (se reprodujo la inyección) y F-12…F-14.

## 12. Segunda auditoría y siguientes revisiones

Dos especialistas independientes revisaron los arreglos sin darlos por buenos:

- validaron la mayoría;
- encontraron la regresión R-01 (la había metido el arreglo W-11), dos textos sin escapar y siete
  defectos del sellado;
- señalaron cinco riesgos pendientes en la adquisición.

Todo eso se arregló y quedó cubierto por las pruebas F-18…F-30. Después, un tercer revisor miró los
arreglos de adquisición (salidas parciales, espacio libre, ewfverify, sonda de disco apagado, sellos
por sesión) y encontró 15 defectos menores y medios, la mayoría ya arreglados (ver
INFORME_AUDITORIA).

Cuarto lote (23/11/2026, sin cambiar cómo se adquiere): se cerraron los defectos que quedaban y no
afectaban a la adquisición (R3-05, R3-07, R3-13, R3-15, R-F11 y la nota de S-11). Se ampliaron las
pruebas F-15, F-22, F-25 y F-26 y se añadió la F-31. Este lote no lo revisó ningún auditor
independiente.

Pruebas reales (25–28/11/2026): volcado de RAM, bloqueo y desbloqueo de escritura (el bloqueo
siguió activo después de reiniciar), imágenes dc3dd y E01 de un USB comparadas con una lectura cruda
independiente, copia lógica con un archivo bloqueado, revisión de cifrado, KAPE, sellos y, con
discos virtuales, disco lleno y destino en la raíz de una unidad. Los hallazgos RR-01…RR-08 los
arreglé con mi autorización y quedaron cubiertos por las pruebas F-32…F-37 y repeticiones reales.
Este lote tampoco lo revisó ningún auditor independiente.

## 13. Limitaciones que quedan

La lista completa está en [LIMITACIONES.md](LIMITACIONES.md). Las principales:

- el bloqueo de escritura es por software, no sustituye a uno físico;
- los sellos necesitan que apuntes el último hash fuera del equipo;
- en Windows, VMware, Hyper-V, VirtualBox, Docker y ADB se han probado en real con VMs, contenedores y
  un emulador, pero no con un teléfono físico ni en otro equipo;
- KAPE 1.3.0.2 no recoge nada en Windows 11 build 26300 (AMBARDFIR ya lo marca como FALLIDO);
- la versión de Linux solo se ha probado en WSL.

## 14. Valoración final

El proyecto está listo para la defensa, con estas condiciones:

1. Usar las copias corregidas de las diapositivas (o corregir las originales con la fe de erratas) y
   revisar cómo están escritos los objetivos frente al anteproyecto aprobado.
2. Enseñar al jurado solo lo que está probado. En Windows, RAM, USB (dc3dd/E01), bloqueo de
   escritura, copia lógica y sellos tienen ejecución real registrada. VMware, VirtualBox, Hyper-V,
   Docker y ADB también, con VMs, contenedores y un emulador de prueba. En Linux,
   lo probado en WSL (INFORME_PRUEBAS, apartado 6), incluidos LiME, KVM, podman y el emulador de
   Android, pero no en un equipo físico.
3. Explicar las limitaciones antes de que pregunten por ellas.

No pongo ninguna nota: la valoración se basa en las pruebas registradas.

## 15. Qué hay en la entrega

```
Entrega_AMBARDFIR_v3.1\
  INFORME_FINAL.md                      este informe
  1_Repositorio_codigo\                 código, pruebas, docs y manifiesto (sin binarios de terceros)
  2_Paquete_completo_local\             lo mismo + Windows\Sistema\herramientas (uso propio/jurado; NO publicar)
  SHA256_ENTREGA.txt                    hashes de todos los archivos de la entrega
```

## 16. Dónde está y qué se ha publicado

La entrega completa está en mi equipo, en
`C:\Users\<usuario>\Desktop\Proyecto Final\Entrega_AMBARDFIR_v3.1\`. El original sigue intacto
(`ProyectoFinal.rar`). El código (lo que hay en `1_Repositorio_codigo`, sin binarios de terceros)
está en mi repositorio https://github.com/Jonnmy/AMBARDFIR, que es privado. Primero se subió a la
rama `v3.1-fusion` y después la fusioné en `main` (pull request #1). El paquete 2, con las
herramientas de terceros, no se publica.
