# Fe de erratas de las diapositivas — AMBARDFIR v3.1

Contraste de las afirmaciones de las presentaciones con el código v3.1. "s11" = diapositiva 11.
Las presentaciones originales **no se han modificado**. El 23/11/2026 se generaron **copias
corregidas** con estas correcciones (carpeta `Diapositivas_corregidas_v3.1`, junto a la entrega, con
su propia lista de cambios `CAMBIOS.md`). No forman parte del repositorio de código: son material
personal del autor.

Presentaciones: **P** = `0 - Proyecto Final Forense.pptx` · **D** = `Defensa-AMBARDFIR-Tribunal.pptx`
· **G** = `Guion-Presentacion.pptx` · **R** = `Preparacion_Defensa_AMBARDFIR.pptx`.

| Dónde | Afirmación | Corrección propuesta | Estado en v3.1 |
|---|---|---|---|
| P s11 | "logs JSONL con cadena de hashes SHA-256" | "Registros de texto plano + archivo de **sellos** JSONL encadenado por SHA-256 que fija el estado de los registros tras cada adquisición y al salir (verificable con Verificar-Sellos.bat)" | Ahora existe, pero en el archivo de sellos, no en los logs: precisar |
| P s18 | "registros encadenados" | "sellos encadenados de los registros" | Precisar |
| P s11 | "forensic.sh (Linux)" | Retirar, o "Linux: trabajo futuro" | **Falsa** |
| P s2, s4, s5, s6 | "hosts Windows y Linux" | "Host Windows; Linux fuera del alcance" | **Falsa** |
| G s7 | "Linux basados en Debian" | Retirar | **Falsa** |
| P s4 | "Registrar automáticamente la cadena de custodia" | "Registrar automáticamente diario y comandos, con sellado encadenado; traspasos y firmas se documentan aparte" | Exagerada |
| P s4, s12, s18 | "cada artefacto se verifica con SHA-256", "garantizando su integridad" | "SHA-256 de cada artefacto, siempre (desde el 20/12/2026). Se compara con el origen en las imágenes de disco (relectura) y en la copia lógica (archivo por archivo); en la RAM, los contenedores y Android solo acredita que el archivo no cambió desde que se copió" | **Falsa** |
| P s12 | "sin alterar la evidencia original" | "Sin escribir sobre el original, con alteraciones necesarias **declaradas**: driver de RAM, suspensión de VM, `docker exec`, temporales" | Exagerada |
| P s6 | "sin móviles" | "Incluye extracción lógica Android vía ADB (probada con un emulador, no con un teléfono físico)" | Inconsistente |
| P s9, s12; D s6 | "logs del daemon", "docker save", "docker logs" | "docker export, cp, inspect, exec" | **Falsa** |
| P s9 | MFT, USN, Prefetch, SRUM vía KAPE | Condicionar: "si se ejecuta KapeTriage con privilegios"; no hay ejecución completa documentada | No respaldada |
| P s10 | "versión auditada" | "versión de los binarios empaquetados (manifiesto SHA-256); el inventario de cada sesión registra lo realmente ejecutado" | Aclarar |
| G s19 | "están todos los comandos que se ejecutaron" | "Están los comandos de adquisición, hash y acciones sobre VMs; algunas copias auxiliares con robocopy y consultas de lectura no pasan por el registro de comandos" | **Falsa** |
| G s20; P s15, s17 | "alteración mínima", "sin modificación" al suspender la VM | "Suspender **altera** el sistema; la memoria es la del instante de la suspensión; queda declarado" | Exagerada |
| D s3 | "30 ISO 27037, 10 RFC 3227… veces citadas: ya las implementaste" | No usar conteos: mencionar no es implementar (muchas menciones están en comentarios) | **Falsa** como argumento |
| D s12 | "Destino en disco separado (ISO 27037 7.1.4)" | "Imagen de disco: destino en el mismo disco **bloqueado**; RAM, copia lógica y KAPE: advertencia con confirmación". Sin número de cláusula | Parcial |
| D s12 | "sin pedir acceso de escritura" | Solo demostrable para `qemu-img -U`; Windows puede escribir al montar volúmenes | No verificable |
| D s12 | "NIST SP 800-131A desaconseja MD5/SHA-1" | "MD5 y SHA-1 tienen colisiones prácticas demostradas; SHA-256 es la elección conservadora" | No verificada |
| D s16; R s2 | "el diario registra comando exacto y versión" | Correcto, con el matiz de que algunas herramientas figuran como "versión no declarada" (solo SHA-256) | Correcto con matiz |

## Copias finales del 12/12/2026

Desde el 29/11/2026 existe la versión para Linux, así que tres filas de la tabla de arriba han
cambiado: "hosts Windows y Linux" (P s2, s4, s5, s6) ya es correcto; "forensic.sh (Linux)"
(P s11) se llama `ambardfir.sh`; y "Linux basados en Debian" (G s7) pasa a "Linux, probado en 24
distribuciones, todas en WSL". Las copias de `Diapositivas_v3.1_final` (junto a la entrega, fuera
del repositorio) recogen eso y además:

- P s11: "Orquestador: AMBARDFIR.bat (Windows) / ambardfir.sh (Linux)".
- P s6: el alcance nombra KVM, podman y Android "probado solo con emulador".
- G s13: decía que se ejecuta `systeminfo`; el código no lo hace. Ahora: "primero comprueba el
  sistema (versión de Windows y arquitectura)".
- D s3: los conteos de menciones dicen que son del código de Windows, y se añaden los de Linux.
- D s18, s19: límites "Linux probado solo en WSL · Android solo con emulador".
- R s5: Hyper-V usa los cmdlets oficiales; la cadena WMI solo se usó para validar.

Los originales y las copias del 23/11/2026 no se tocaron.

La diapositiva 12 de esas copias finales es anterior al 20/12/2026 y todavía dice que el operador
puede omitir el SHA-256: ya no es así (ver la fila "P s4, s12, s18").

## Frase sugerida para el sellado (defensa oral)

> "Los registros son texto plano. Cada adquisición y el cierre generan un sello con el SHA-256 y la
> longitud de cada registro, encadenado con el sello anterior. Eso detecta cualquier cambio
> posterior siempre que el hash final se haya anotado fuera del equipo; sin ese anclaje externo,
> quien controle todos los archivos podría rehacer la cadena, y por eso el anclaje forma parte del
> procedimiento."
