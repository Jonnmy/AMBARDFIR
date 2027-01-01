# Visión general del proyecto

AMBARDFIR es mi proyecto final del Tecnólogo en Informática Forense del ITLA. Este documento explica de dónde sale, cómo
está construido, por qué se hizo así y qué enseñaron las pruebas. Para usarlo están las guías de
[Windows](USO.md) y [Linux](LINUX.md).

| Autor | Euclides Junior Ángeles Alcántara |
|---|---|
| Versión | 3.1.6, del 1 de enero de 2027 |
| Alcance | Adquisición, comprobación, registro y sellado. No analiza la evidencia |
| Sistemas | Windows 11 con PowerShell 5.1 y Linux con bash 4 o posterior |
| Lenguajes | Batch, PowerShell y Bash |
| Licencia | MIT. Las herramientas que lanza tienen las suyas |

[Contexto](#contexto) | [Objetivos](#objetivos) | [Arquitectura](#arquitectura) |
[Decisiones técnicas](#decisiones-técnicas) | [Procedimiento](#procedimiento-forense) |
[Sellos](#sellos-de-los-registros) | [Pruebas](#pruebas-y-resultados) | [Limitaciones](#limitaciones) |
[Aprendizajes](#aprendizajes)

## Contexto

Una adquisición puede pasar por cinco o seis herramientas distintas. Cada una tiene su sintaxis, su registro y su forma
de decir que ha terminado, y quien examina tiene que unir todo eso después para explicar qué hizo. Si falta un comando,
una hora o un hash, la evidencia puede estar bien copiada y ser difícil de defender.

El proyecto empezó llamándose ForensicScript y fue creciendo:

| Versión | Fecha | Qué cambió |
|---|---|---|
| v3.0 | agosto de 2026 | Primera versión completa. Solo para Windows, sin manuales ni pruebas repetibles |
| v3.1 | 29/11/2026 | Versión para Linux, sellos encadenados y arreglos de la auditoría del código |
| v3.1.1 a v3.1.3 | diciembre de 2026 | SHA-256 siempre, copia lógica comparada con el origen y fallos vistos en pruebas reales |
| v3.1.4 | 26/12/2026 | Fallos que salieron al contrastar la documentación con el código |
| v3.1.5 | 31/12/2026 | Diarios de Windows escritos en la carpeta de otra evidencia o sin sellar |
| v3.1.6 | 01/01/2027 | Comentarios del código y documentación; el programa no cambia |

El detalle está en el [CHANGELOG](../CHANGELOG.md).

## Objetivos

Cada objetivo, con lo que lo resuelve en el código y las pruebas que lo cubren. Los códigos son los del
[informe de pruebas](INFORME_PRUEBAS.md).

| Objetivo | Cómo se resolvió | Pruebas |
|---|---|---|
| Reunir la adquisición en un solo menú | Los mismos siete módulos en `AMBARDFIR.bat` y `ambardfir.sh` | F-01, F-10, apartados 5 y 6 |
| Dejar constancia de lo que se hizo | Comando exacto, hora UTC, duración y código real en `Forensic_Commands.log`; decisiones en el diario | F-12, F-55, F-71, F-72 |
| No dar por bueno lo que no se comprobó | Tamaño, recuento de archivos, relectura del origen y marcas de parcial | F-32, F-34, F-49, F-50, F-63 |
| No pisar evidencia ni escribir en el disco que se copia | Nombres únicos y comprobación del destino | F-16, F-41, F-45, F-78 |
| Detectar cambios en los registros | Sellos encadenados con SHA-256 y un verificador por sistema | F-02 a F-07, F-85, sellos cruzados |

## Arquitectura

Las dos versiones son programas independientes con las mismas capas. Lo que comparten es el formato del diario y de los
sellos. El [README](../README.md#arquitectura) tiene el esquema general.

| Capa | Windows | Linux |
|---|---|---|
| Menú, sesión y datos del caso | `AMBARDFIR.bat` | `ambardfir.sh` |
| Letra y tamaño de la consola | `console_font.ps1` | Los del terminal |
| Módulos | Dentro del `.bat` | `modulos/`: `ram.sh`, `triaje.sh`, `discos.sh`, `vm.sh`, `docker.sh`, `adb.sh`, `bloqueo.sh` |
| Ejecución y CTRL+C | `launch_noctrlc.ps1`, `forensic_wrapper.ps1` | `acquire()` en `lib/adquirir.sh` |
| Destino y carpeta del caso | `dest_volume.ps1`, `case_folder.ps1` | `lib/comun.sh` |
| Comparación con el origen | `source_hash.ps1` | `modulos/discos.sh` |
| Hash de la evidencia | HashMyFiles | `hash_evidence()` en `lib/adquirir.sh` |
| Máquinas virtuales | `vm_meta.ps1`, `hv_savedstate_to_raw.ps1`, `Listar-DiscosVM.ps1` | `modulos/vm.sh` |
| Cifrado | `PreAdquisicion-Cifrado.ps1` | `modulos/discos.sh` |
| Sellos | `journal_seal.ps1` | `lib/sello.sh` |
| Verificación | `Verificar-Sellos.bat` | `verificar_sellos.sh` |

Así pasa una adquisición por la versión de Windows:

```mermaid
sequenceDiagram
    actor E as Examinador
    participant A as AMBARDFIR.bat
    participant W as forensic_wrapper.ps1
    participant H as Herramienta
    participant S as journal_seal.ps1

    E->>A: Elige módulo, origen y destino
    A->>A: Comprueba el destino y el nombre
    opt Primera adquisición de la sesión
        A->>A: Guarda el SHA-256 de cada herramienta
    end
    A->>W: Comando exacto
    W->>H: La ejecuta aislada de CTRL+C
    opt Se pulsa CTRL+C
        W->>E: Pregunta si se corta
    end
    H-->>W: Código de salida real
    W-->>A: Éxito, error o cancelado, y el código real
    A->>A: Anota el comando y el resultado
    A->>S: Sella los registros
    A->>A: Comprueba lo que se copió
    A->>A: Calcula los hashes de la evidencia
    A->>S: Sella otra vez, con el informe de hash
    S-->>E: Hash del sello en pantalla
```

En Linux el recorrido es el mismo, con la ejecución en un grupo de procesos propio y el inventario de herramientas al
arrancar.

## Decisiones técnicas

| Decisión | Motivo o consecuencia |
|---|---|
| Batch y PowerShell en Windows, Bash en Linux | Ya están en el sistema: no hay que instalar nada en el equipo que se analiza |
| Las herramientas de terceros no van en el repositorio | Varias no se pueden redistribuir. A cambio, cada sesión guarda el SHA-256 de las que usa |
| La herramienta se ejecuta aislada de CTRL+C | Una pulsación por error no deja una imagen a medias |
| El SHA-256 no se puede desactivar | MD5 y SHA-1 solo se añaden para comparar con otras herramientas |
| Sellos por puntos de control y no por línea | Se sella tras cada adquisición y al salir. Lo escrito después del último sello queda sin proteger |
| El último hash se apunta a mano | Quien pueda escribir en todos los archivos podría rehacer la cadena. El formulario en papel queda fuera de su alcance |
| Bloquear o avisar según el caso | La imagen de un disco en el mismo disco se bloquea. En la RAM se avisa, porque a veces no hay otro medio |
| Declarar lo que altera el equipo | El driver de la RAM, suspender una VM o usar `docker exec` cambian el origen. Se pide confirmación o se anota |

## Procedimiento forense

Qué hace el programa y qué sigue siendo trabajo de quien examina:

| Fase | AMBARDFIR | Quien examina |
|---|---|---|
| Preparación | Revisa permisos y herramientas y crea la carpeta del caso | Prepara el medio externo y escribe caso, evidencia y nombre |
| Identificación | Lista discos, VMs, contenedores y teléfonos; puede buscar cifrado | Elige el origen y dice si está en uso |
| Adquisición | Comprueba el destino, ejecuta la herramienta y recoge su código real | Respeta el orden de volatilidad |
| Comprobación | Calcula el SHA-256 y, donde se puede, lo compara con el origen | Revisa el resultado antes de desmontar nada |
| Preservación | Sella los registros | Apunta el hash del último sello fuera del equipo |
| Documentación | Escribe el diario, los comandos y los informes de hash | Rellena el [formulario de custodia](FORMULARIO_CADENA_CUSTODIA.md), con precintos, traspasos y firmas |

Lo que queda escrito, y qué cubren los sellos en Windows:

```mermaid
flowchart LR
    subgraph raiz["Logs/ junto al programa"]
        G0["Forensic_Journal_Global.log<br/>lo anterior a identificar el caso"]
    end
    subgraph caso["Evidencias/CASO-01/"]
        F["Caso.txt"]
        subgraph ev["EV-01/"]
            X["La evidencia"]
            K["Informes de hash y de comparación"]
            D["Forensic_Journal.log"]
        end
        subgraph logs["Logs/"]
            G["Forensic_Journal_Global.log"]
            M["Forensic_Commands.log"]
            I["Herramientas_SHA256_fecha.txt"]
            Z["Forensic_Seals.jsonl"]
        end
    end
    X -- "SHA-256" --> K
    G0 --> Z
    K --> Z
    D --> Z
    G --> Z
    M --> Z
    I --> Z

    classDef sellado fill:#2a1c0c,stroke:#f5a623,color:#f7ead4
    classDef sello fill:#f5a623,stroke:#b06a12,color:#120d07
    classDef fuera fill:#1c1a17,stroke:#8a7f70,color:#f7ead4,stroke-dasharray:5 4
    class G0,K,D,G,M,I sellado
    class Z sello
    class F,X fuera
    style raiz fill:none,stroke:#b06a12
    style caso fill:none,stroke:#b06a12
    style ev fill:none,stroke:#8a7f70
    style logs fill:none,stroke:#8a7f70
```

La evidencia no entra en los sellos directamente: lo que se sella es el informe con su hash. En Windows, `Caso.txt`
queda sin sellar (ver [LIMITACIONES](LIMITACIONES.md#hashes-registros-y-custodia)).

## Sellos de los registros

Cada sello es una línea JSON con el tamaño y el SHA-256 de cada registro en ese momento, el hash del sello anterior y el
suyo propio. Como los registros solo crecen, lo que se selló tiene que seguir igual al principio del archivo.

```mermaid
flowchart LR
    S1["<b>Sello 1</b><br/>anterior: 64 ceros<br/>SHA-256 de los registros<br/>hash del sello 1"]
    S2["<b>Sello 2</b><br/>anterior: hash del sello 1<br/>SHA-256 de los registros<br/>hash del sello 2"]
    S3["<b>Sello 3</b><br/>anterior: hash del sello 2<br/>SHA-256 de los registros<br/>hash del sello 3"]
    P["<b>Formulario de custodia</b><br/>hash del último sello,<br/>apuntado a mano"]
    S1 --> S2 --> S3 --> P

    classDef sello fill:#2a1c0c,stroke:#f5a623,color:#f7ead4
    classDef papel fill:#f5a623,stroke:#b06a12,color:#120d07
    class S1,S2,S3 sello
    class P papel
```

| Si alguien | El verificador |
|---|---|
| Cambia una línea ya sellada | Falla en todos los sellos que la cubren |
| Borra o edita un sello intermedio | Falla: la cadena no encaja |
| Borra los últimos sellos | No lo nota. Lo delata el hash apuntado en el formulario |
| Rehace la cadena entera | No lo nota. También lo delata ese hash |
| Escribe después del último sello | Avisa de que hay líneas sin sellar |

Un sello prueba que el registro no cambió desde ese momento. No prueba quién lo escribió, y la hora es la del equipo.

## Pruebas y resultados

Las pruebas automáticas de la v3.1.6 pasan en Windows 11 (7 estáticas y 86 funcionales). Las de Linux son de la v3.1.4,
con el mismo código, y pasan en cinco distribuciones sobre WSL 2 (71 funcionales en cada una). Los sellos hechos en un
sistema se verifican en el otro. La tabla por sistema está en el [README](../README.md#pruebas).

Las adquisiciones reales se hicieron sobre objetivos de prueba: la RAM de mi equipo, un USB, discos virtuales, VMs,
contenedores y el emulador de Android. No se repitieron todas en cada versión. Algunos resultados medidos:

| Qué se probó | Resultado | Prueba y versión |
|---|---|---|
| Volcado de RAM con DumpIt | 35 420 372 992 bytes. Tres cálculos del SHA-256 dan lo mismo | L-01, v3.1 |
| Imagen de un USB con dc3dd | Igual a una lectura del disco hecha aparte, y a otra de cuatro días después | L-03, v3.1 |
| Imagen RAW de una VM de VMware | Mismo SHA-256 que una conversión independiente | RW-08b, v3.1.3 |
| Discos de prueba en cinco distribuciones de Linux | Entre 8 y 13 comprobaciones en cada una, todas correctas | R3-01 de Linux, v3.1.2 |
| Triaje con KAPE | Fallido: copió 0 de 1 319 archivos y salió con código 0 | L-13, v3.1 |

Todas las pruebas, con las que fallaron, están en el [informe](INFORME_PRUEBAS.md) y sus
[resultados guardados](../Pruebas/resultados). Son pruebas propias en un solo equipo: no validan el programa para
cualquier entorno.

## Limitaciones

- El bloqueo de escritura es por software.
- Copiar la RAM modifica el equipo, y el volcado no corresponde a un único instante.
- No se ha probado con un teléfono físico ni con Linux instalado en un equipo físico.
- La v3.1 solo se ha ejecutado en Windows 11.
- No lleva la cadena de custodia completa ni declara cumplir ninguna norma.

La lista entera está en [LIMITACIONES](LIMITACIONES.md).

## Aprendizajes

- KAPE terminó con código 0 sin haber copiado ningún archivo, y AMBARDFIR lo daba por completado. Desde entonces el
  resultado sale de contar lo copiado, no del código de salida (RR-05).
- Varios fallos no aparecieron en las pruebas simuladas. La protección contra sobrescritura, por ejemplo, fallaba con un
  destino en la raíz de una unidad, y eso solo salió en las pruebas reales (RR-06).
- Una corrección de la v3.1 impedía arrancar desde una ruta con paréntesis (hallazgo R-01). Se vio en la segunda
  auditoría, y ahora tiene su propia prueba (F-18).
- La presentación del proyecto hablaba de registros encadenados que el código todavía no tenía (hallazgo F-01). Se
  hicieron en la v3.1.
- Comparar las guías con el código sacó los fallos que corrige la v3.1.4.
- El verificador de sellos daba CORRECTO con diarios que nunca se habían sellado, porque solo mira lo que está en la
  lista. Salió al investigar otro fallo, y desde la v3.1.5 una prueba comprueba que todo diario escrito entra en ella
  (F-86).
- Hizo falta separar cuatro resultados (correcto, parcial, fallido y sin verificar), porque con «bien» y «mal» no se
  podía decir lo que no se había comprobado.

## Lo que falta

Probar con un teléfono físico, con Linux en un equipo físico y con un disco físico conectado a una VM de Hyper-V, y
corregir lo que queda [pendiente de la auditoría](INFORME_AUDITORIA.md#pendiente).
