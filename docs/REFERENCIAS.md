# Referencias

Guías y normas consultadas. Se comprobaron título, autores y fecha en la página de cada editor (15/11/2026).
Los textos completos de las normas ISO y UNE son de pago y no se han contrastado: AMBARDFIR no declara cumplir
ninguna.

## Normas y guías

1. **ISO/IEC 27037:2012**. *Information technology — Security techniques — Guidelines for
   identification, collection, acquisition and preservation of digital evidence*. ISO/IEC JTC 1/SC 27.
   1.ª edición, 2012. No se ha comprobado si sigue vigente o hay una edición posterior.
   <https://www.iso.org/standard/44381.html>
   Uso en el proyecto: principios de identificación, recolección, adquisición y preservación;
   minimización de la alteración; documentación. No cubre la preparación forense ni el análisis.
2. **NIST SP 800-86**. Kent, K.; Chevalier, S.; Grance, T.; Dang, H. *Guide to Integrating Forensic
   Techniques into Incident Response*. NIST, agosto de 2006. DOI 10.6028/NIST.SP.800-86.
   <https://csrc.nist.gov/pubs/sp/800/86/final>
   Uso: proceso recolección–examen–análisis–informe; preservación de logs.
3. **NIST SP 800-101 Rev. 1**. Ayers, R.; Brothers, S.; Jansen, W. *Guidelines on Mobile Device
   Forensics*. NIST, mayo de 2014. DOI 10.6028/NIST.SP.800-101r1.
   <https://csrc.nist.gov/pubs/sp/800/101/r1/final>
   Uso: el módulo ADB realiza una **extracción lógica** (nivel 2 de la clasificación de la guía),
   no física.
4. **RFC 3227 / BCP 55**. Brezinski, D.; Killalea, T. *Guidelines for Evidence Collection and
   Archiving*. IETF, febrero de 2002. <https://www.rfc-editor.org/info/rfc3227/>
   Uso: orden de volatilidad; no confiar en binarios del sistema analizado; documentación.

## Otras referencias citadas en el código

No se comprobaron en su fuente: ISO/IEC 27042:2015 (análisis e interpretación), NIST SP 800-131A (transición de
algoritmos criptográficos), NIST CFTT, SWGDE y la *ACPO Good Practice Guide for Digital Evidence*.

De **ISO/IEC 27041:2015** (*Guidance on assuring suitability and adequacy of incident investigative method*, 1.ª edición,
junio de 2015) se comprobaron el título y el índice en la
[vista previa oficial](https://www.vde-verlag.de/iec-normen/preview-pdf/info_isoiec27041{ed1.0}en.pdf) el 01/01/2027, no
el texto completo. El programa la nombra, sin apartados, entre las referencias del inventario de herramientas y del
informe de memoria de VMware. Registrar la versión de cada herramienta es una decisión de AMBARDFIR, para saber con qué se
hizo cada adquisición, y no se atribuye a esa norma.

Los [informes originales de la auditoría](https://github.com/Jonnmy/AMBARDFIR/tree/v3.1.6/docs/anexos), que siguen en la
etiqueta v3.1.6, mencionan cláusulas de ISO/IEC 27037, 27041 y 27042, sin contrastar. Los apartados 3.1.1, 3.1.2 y 4.2.2
de NIST SP 800-86 que citan se comprobaron en el índice del documento oficial.

## Documentación de herramientas

- dc3dd, libewf (ewfacquire), FTK Imager CLI, DumpIt, WinPmem, KAPE, VBoxManage, vmrun,
  qemu-img, Docker CLI (`export`, `cp`, `inspect`, `exec`), Android `adb`: documentación oficial de cada
  fabricante (ver [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md)).
- Microsoft: `robocopy` (parámetros `/R`, `/W`, `/COPYALL`, `/COPY:DAT`, códigos de salida 0–7 éxito
  y ≥8 error); `Set-Disk -IsReadOnly`; variable `NoDefaultCurrentDirectoryInExePath`.

## Cómo se usan

De las guías salen principios como el orden de volatilidad, documentar lo que se altera y guardar la copia en un medio
distinto del origen. Usar SHA-256 en lugar de MD5 o SHA-1 es una práctica general.

Otras decisiones son del proyecto y no se atribuyen a ninguna norma: avisar, sin bloquear, cuando el destino de la RAM
está en el volumen del sistema, y sellar los registros por puntos de control y no línea a línea.
