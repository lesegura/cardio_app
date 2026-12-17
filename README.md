# CESPEd | Lectura de ECG

Abra Cardio_app.Rmd en RStudio con Run Document o ejecute Iniciar.cmd. Use R con shiny, rmarkdown, knitr, processx y jsonlite, Pandoc y Python con pypdfium2, Pillow y openpyxl. El lanzador local usa R 4.5.3 y Pandoc de RStudio. KARDIA_PYTHON permite elegir el ejecutable.

## Asignaciones

Prepare un libro Excel privado con una fila por PDF en la hoja activa. Las primeras tres columnas deben tener estos nombres y contener texto.

| registro_ensanut | nombre | apellidos |
|---|---|---|
| Ejemplo01 | Ana | García |
| Ejemplo02 | Ana | García |
| Ejemplo03 | Luis | Soto |

El ID debe coincidir exactamente con el nombre del PDF sin extensión. Conserve los ceros iniciales. Use letras ASCII, números, guiones o guiones bajos. Repita el nombre completo para todos los ECG del mismo lector. No repita identificadores. Los nombres admiten diferencias de mayúsculas y espacios. Los acentos deben coincidir. Dos personas con nombres idénticos no se pueden distinguir en este piloto.

KARDIA_ASSIGNMENTS indica la ruta absoluta del libro. Por defecto se usa asignaciones.xlsx dentro de KARDIA_DATA (%LOCALAPPDATA%\KardiaAssigned en Windows). Si falta el libro, la aplicación no abre informes. Reinicie las sesiones tras cambiar el libro. No reasigne lecturas guardadas. Un bloqueo .lock tras una interrupción requiere verificar que no haya escritores antes de retirar el directorio vacío.

Guarde antes de descargar. Cada lector exporta su conjunto, incluidos pendientes. Las columnas nombre_lector y apellidos_lector identifican al lector que guardó la última versión. Los pendientes quedan sin firma. Versiones y exportaciones contienen datos vinculables y requieren almacenamiento privado persistente.

## Dropbox

El modo predeterminado local lee KARDIA_SOURCE (../Kardia). Para la API configure las variables en el servidor antes de iniciar R. Nunca guarde secretos en el proyecto ni en Git.

1. Registre una aplicación en https://www.dropbox.com/developers/apps con files.metadata.read y files.content.read. App Folder limita la autorización a la carpeta de la aplicación. La carpeta existente fuera de ella requiere Full Dropbox, que concede lectura más amplia. La ruta configurada limita lo que consulta el programa.
2. Configure KARDIA_BACKEND=dropbox y KARDIA_DROPBOX_FOLDER=/HU/CESPEd/Cardio/Kardia. Para App Folder use una ruta relativa a su raíz, por ejemplo /Kardia.
3. Para una prueba breve defina DROPBOX_ACCESS_TOKEN. Para uso continuo solicite acceso offline mediante OAuth y defina DROPBOX_APP_KEY, DROPBOX_REFRESH_TOKEN y DROPBOX_APP_SECRET si corresponde. Quite el token temporal porque tiene prioridad. Consulte https://developers.dropbox.com/oauth-guide.
4. Configure KARDIA_PDF_PASSWORD en el servidor. En local sin esta variable se solicita la contraseña. Dropbox transfiere el PDF cifrado al servidor en cada cambio de página. El navegador recibe la página renderizada. Verifique que la transferencia esté autorizada.

## Límites del piloto

Los nombres declarados no autentican al lector. No publique con datos clínicos hasta vincular la lista con identidades autenticadas y disponer de almacenamiento central protegido. El sistema de archivos local no proporciona persistencia en un alojamiento efímero. La aplicación no crea enlaces compartidos ni modifica Dropbox mediante la API.
