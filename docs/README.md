# Documentación de AMBARDFIR

Para conocer el proyecto, empieza por la [visión general](PROJECT_OVERVIEW.md). Para usarlo en Windows, el orden es
requisitos, instalación, herramientas y uso. En Linux está todo en una sola guía.

## Para usarlo

| Documento | Qué hay |
|---|---|
| [REQUISITOS](REQUISITOS.md) | Versiones de Windows, permisos y componentes que hacen falta |
| [INSTALACION](INSTALACION.md) | Preparar el disco externo, colocar las herramientas y comprobar que funciona |
| [HERRAMIENTAS_TERCEROS](HERRAMIENTAS_TERCEROS.md) | De dónde se descarga cada herramienta de Windows, su licencia y su carpeta |
| [USO](USO.md) | El menú y los módulos de Windows, los registros y los sellos |
| [LINUX](LINUX.md) | Requisitos, instalación, uso, pruebas y limitaciones de la versión de Linux |
| [Herramientas de Linux](../Linux/herramientas/README.md) | Cuáles se usan y cómo se colocan |
| [FORMULARIO_CADENA_CUSTODIA](FORMULARIO_CADENA_CUSTODIA.md) | Plantilla para precintos, traspasos, firmas y el hash del último sello |

## Para entenderlo

| Documento | Qué hay |
|---|---|
| [PROJECT_OVERVIEW](PROJECT_OVERVIEW.md) | Contexto, objetivos, arquitectura, decisiones, sellos y aprendizajes |
| [INFORME_FINAL](INFORME_FINAL.md) | Componentes y cambios desde la v3.0 hasta la v3.1.5 |
| [REFERENCIAS](REFERENCIAS.md) | Guías y normas consultadas, y cuáles no se han contrastado |
| [CHANGELOG](../CHANGELOG.md) | Cambios de cada versión |

## Para comprobarlo

| Documento | Qué hay |
|---|---|
| [INFORME_PRUEBAS](INFORME_PRUEBAS.md) | Todas las pruebas, automáticas y reales, con las que fallaron |
| [LIMITACIONES](LIMITACIONES.md) | Lo que no hace, no garantiza o no se ha probado |
| [INFORME_AUDITORIA](INFORME_AUDITORIA.md) | Qué encontraron las revisiones del código y cómo se arregló |
| [MANIFIESTO_HERRAMIENTAS_SHA256](../MANIFIESTO_HERRAMIENTAS_SHA256.txt) | Hashes de las herramientas usadas en las pruebas de Windows |

### Informes originales de las revisiones

Los escribió Claude, de Anthropic, en noviembre de 2026, con instrucciones distintas para cada parte. No son una
auditoría independiente, aunque A4 y A6 usen esa palabra. Se conservan como se escribieron, con los números de línea del
código de aquel momento.

| Anexo | Revisión |
|---|---|
| [A1](anexos/A1_auditoria1_windows.md) | Primera auditoría, sobre la v3.0: Batch y PowerShell |
| [A2](anexos/A2_auditoria1_forense.md) | Primera auditoría: parte forense |
| [A3](anexos/A3_auditoria1_seguridad_qa.md) | Primera auditoría: seguridad y control de calidad |
| [A4](anexos/A4_auditoria2_windows_seguridad.md) | Segunda auditoría: Windows y seguridad |
| [A5](anexos/A5_auditoria2_forense.md) | Segunda auditoría: parte forense |
| [A6](anexos/A6_revision3_lote_adquisicion.md) | Tercera revisión: arreglos de adquisición de la v3.1 |

### Resultados guardados

El informe de pruebas explica cada campaña. Estos archivos son la salida que se guardó, con el nombre del equipo y del
usuario sustituidos.

| Archivo | Clase | Código probado | Fecha |
|---|---|---|---|
| [funcional_v31](../Pruebas/resultados/RESULTADOS_funcional_v31.txt) | Automáticas de Windows | v3.1.5 | 31/12/2026 |
| [linux_v31](../Pruebas/resultados/RESULTADOS_linux_v31.txt) | Automáticas de Linux, sellos cruzados y reales en WSL 2 | De la v3.1 a la v3.1.4, por tandas | 29/11 a 26/12/2026 |
| [windows_VM_20261213](../Pruebas/resultados/RESULTADOS_windows_VM_20261213.txt) | Reales: VMs, Docker, ADB y CTRL+C | v3.1 | 13/12/2026 |
| [windows_reales_20261220](../Pruebas/resultados/RESULTADOS_windows_reales_20261220.txt) | Reales, sin administrador | v3.1 con los arreglos de diciembre | 20/12/2026 |
| [linux_reales_20261220](../Pruebas/resultados/RESULTADOS_linux_reales_20261220.txt) | Reales, en Debian | v3.1 con los arreglos de diciembre | 20/12/2026 |

## Capturas

Son pantallas reales con archivos, casos y nombres de equipo de prueba. El programa muestra «v3.1» en toda la serie, así
que la versión exacta se indica aquí. Las del README son recortes de estas, con un marco.

| Imagen | Qué se ve | Sistema | Versión |
|---|---|---|---|
| [menu-principal](img/menu-principal.png) | El menú. La advertencia sale porque se abrió sin administrador | Windows 11 | v3.1.4 |
| [copia-logica](img/copia-logica.png) | Cinco archivos copiados y comparados con el origen | Windows 11 | v3.1.4 |
| [sesion-copia-logica](img/sesion-copia-logica.gif) | La misma clase de copia, animada desde el arranque hasta la salida | Windows 11 | v3.1.4 |
| [registro-comandos](img/registro-comandos.png) | El informe de comparación de esa sesión y su entrada en el registro de comandos | Windows 11 | v3.1.4 |
| [verificar-sellos](img/verificar-sellos.png) | Los sellos de un caso intacto y los de una copia con una palabra cambiada | Windows 11 | v3.1.4 |
| [pruebas-estaticas](img/pruebas-estaticas.png) | Las siete pruebas estáticas | Windows 11 | v3.1.4 |
| [linux-imagen-dc3dd](img/linux-imagen-dc3dd.png) | Imagen de un disco de prueba de 48 MB y relectura del origen | Debian en WSL 2 | v3.1.3 |

[terminal.svg](img/terminal.svg), en la guía de Linux, no es una captura: es el texto del arranque pasado a SVG.
