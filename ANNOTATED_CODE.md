# Cardio app | Annotated source

This guide follows one reading from the Windows launcher to the Excel workbook. Run the app with **Iniciar.cmd**. The blocks below reproduce each file in order. Join the blocks under each filename without inserting extra lines. R functions span several blocks.

**Before using real records** use one reader and one browser window per data folder. A PDF password unlocks a report. It does not authenticate a reader. The browser receives rendered pages, which can include patient identifiers. Saved versions and Excel files contain linkable data and require protected storage.

**Editing the app** change the source files first and update this guide alongside them. The most important dependency is column order. Changing the form schema also requires checking the numeric positions in the R code and testing the export.

## Iniciar.cmd

### Start the local server

The launcher changes to its own directory so relative paths resolve correctly. It expects R 4.5.3 under LOCALAPPDATA and binds Shiny to the loopback address. The console stays open on error.

~~~bat
@echo off
cd /d "%~dp0"
"%LOCALAPPDATA%\Programs\R\R-4.5.3\bin\Rscript.exe" --vanilla -e "shiny::runApp('.',host='127.0.0.1',launch.browser=TRUE)"
if errorlevel 1 pause
~~~

## app.R

### Locate reports and validate IDs

The three environment variables override the Python executable, input folder and output folder. The scan runs at startup. Only matching PDF names enter the registry. Removing the extension keeps leading zeros. Empty registries and case-insensitive duplicate IDs stop startup. Restart after adding PDFs.

~~~r
if(!l10n_info()[["UTF-8"]]) Sys.setlocale("LC_CTYPE","English_United States.utf8")
library(shiny)
py <- Sys.getenv("KARDIA_PYTHON",file.path(Sys.getenv("USERPROFILE"),".cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe"))
src <- Sys.getenv("KARDIA_SOURCE",file.path("..","Kardia"))
dest <- Sys.getenv("KARDIA_DATA",file.path(Sys.getenv("LOCALAPPDATA"),"KardiaPilot"))
dir.create(dest,recursive=TRUE,showWarnings=FALSE)
files <- list.files(src,"^[[:alnum:]_-]+[.]pdf$",full.names=TRUE,ignore.case=TRUE)
ids <- tools::file_path_sans_ext(basename(files))
stopifnot(length(ids)>0,!anyDuplicated(tolower(ids)))
~~~

### Map the proposed fields

Each schema entry starts with the Spanish label. The remaining strings define options. The app uses a leading number as the stored code and keeps the full text when no code exists. Positions 24 and 25 end with explanatory text about burden, which is excluded from selectable options.

~~~r
schema <- jsonlite::read_json("schema.json",simplifyVector=FALSE)
schema <- lapply(schema,unlist)
nm <- strsplit("registro_ensanut tercer_electrodo calidad interpretacion_kardia fc_kardia ritmo fc eje_qrs pr_ms qrs_ms qt_ms qtc_fridericia_ms hvi hvd cai cad repolarizacion depresion_st elevacion_st ondas_q conduccion_iv conduccion_av pausas ectopia_sv ectopia_v conclusion conteo_sv_30s conteo_v_30s carga_sv_pct carga_v_pct estado"," ")[[1]]
multi <- c(14,17:25)
nums <- c(5,7,9:12,27:28)
opts <- lapply(schema,function(x){
 x <- x[-1]
 setNames(sub("^([0-9]+) .*","\\1",x),x)
})
for(i in 24:25) opts[[i]] <- head(opts[[i]],-1)
~~~

### Pass data to Python

The export branch writes temporary JSON under the data directory and schedules cleanup on return. It contains readings. The rendering branch sends the password and PDF path through standard input. The helper returns JSON. Avoid logging request bodies.

~~~r
callpy <- function(data){
 if(!is.null(data$out)){
  f <- tempfile(tmpdir=dest)
  on.exit(unlink(f))
  jsonlite::write_json(data,f,auto_unbox=TRUE,na="null")
  res <- processx::run(py,"helper.py",stdin=f)
  stopifnot(isTRUE(jsonlite::fromJSON(res$stdout)$ok))
  return(invisible(TRUE))
 }
 p <- processx::process$new(py,"helper.py",stdin="|",stdout="|",stderr="|")
 on.exit(if(p$is_alive()) p$kill())
 p$write_input(paste0(jsonlite::toJSON(data,auto_unbox=TRUE,na="null"),"\n"))

 ans <- jsonlite::fromJSON(p$read_all_output())
 if(isTRUE(ans$error)) stop("Error de lectura o escritura")
 ans
}
~~~

### Retrieve the latest version

The filename begins with the exact ID and an underscore. Sorting timestamped files by name lets the app read the last saved version. An empty list represents an ID without a reading.

~~~r
readrec <- function(id){
 f <- list.files(dest,paste0("^",id,"_[0-9]+[.]rds$"),full.names=TRUE)
 if(length(f)) readRDS(tail(f,1)) else list()
}
~~~

### Build the dictionary

The first 26 entries come from the proposal. Two counts, two burden estimates and a completion status extend the export to 31 columns.

~~~r
dictionary <- list()
for(i in 1:26) for(v in if(length(schema[[i]])>1) schema[[i]][-1] else "Entrada directa")
 dictionary <- append(dictionary,list(c(nm[i],schema[[i]][1],v)))
for(i in 27:31) dictionary <- append(dictionary,list(c(nm[i],"Piloto",if(i<=28)"N\u00famero de extras\u00edstoles en 30 s" else if(i<=30)"100 * 2 * conteo / FC del lector" else "Pendiente / Borrador / Completo")))
dictionary <- append(dictionary,list(c("General","Selecci\u00f3n m\u00faltiple","Separador |. Sin c\u00f3digo se conserva el texto. Celda vac\u00eda = sin dato.")))
~~~

### Assemble one row per PDF

Export includes pending records. A missing response stays blank. Code zero is a recorded answer. Multiple choices share a cell separated by a vertical bar. The estimated percentage equals 200 times the 30-second count divided by the reader heart rate in beats per minute. For example, two beats at 80 bpm give 5%. A missing count or a missing or nonpositive rate leaves the result blank.

~~~r
export <- function(path){
 rows <- lapply(ids,function(id){
  x <- readrec(id)
  r <- rep(list(NA),31); r[[1]] <- id
  for(i in 2:28){
   v <- x[[nm[i]]]
   if(length(v) && !is.na(v[1]) && nzchar(v[1])) r[[i]] <- if(i %in% nums || (!i %in% multi && grepl("^\\d+$",v[1]))) as.numeric(v) else paste(v,collapse="|")
  }
  for(i in 27:28) if(isTRUE(r[[7]]>0)) r[[i+2]] <- 200*r[[i]]/r[[7]]
  r[[31]] <- x$estado %||% "Pendiente"
  r
 })
 callpy(list(names=nm,rows=rows,dict=dictionary,out=path))
}
~~~

### Supply defaults

This operator substitutes a default only for NULL. Empty strings, zero and NA retain their distinct meanings.

~~~r
"%||%" <- function(x,y) if(is.null(x)) y else x
~~~

### Lay out the workspace

The embedded CSS assigns 60% of the available grid width to the report and 40% to the form. On narrow screens the two panels stack vertically.

~~~r
ui <- fluidPage(lang="es",tags$head(tags$style(HTML("
body{background:#eff4f5;color:#163849;font:15px system-ui;padding:16px}
header,.bar{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-bottom:10px}
header{justify-content:space-between}strong{font-size:21px}
.layout{display:grid;grid-template-columns:60fr 40fr;gap:16px}
section{background:white;padding:16px;border-radius:12px;min-width:0}
.scroll{height:calc(100vh - 210px);overflow:auto}
.btn-primary{background:#086b65;border:none}.form-group{width:100%!important}
h4{color:#08756f;font-weight:bold}.selectize-dropdown-content .option{white-space:normal}
@media(max-width:850px){.layout{display:block}.scroll{height:55vh}}
"))),tags$header(strong("CESPEd  /  Lectura de ECG"),textOutput("status",inline=TRUE),
 downloadButton("xlsx","Exportar Excel")),uiOutput("main"))
~~~

### Track the active report

k selects the report and pg selects its page. pic stores the rendered image and pw holds the password for this session. revn triggers a progress refresh. gen distinguishes input controls across reports.

~~~r
server <- function(input,output,session){
 k <- reactiveVal(1L); pg <- reactiveVal(1L); pic <- reactiveVal(); pw <- reactiveVal()
 revn <- reactiveVal(0); gen <- reactiveVal(0)
~~~

### Load a page before changing IDs

A failed render leaves the existing selection intact. A successful change of report increments gen so previous answers cannot be read through the new input names.

~~~r
 showpage <- function(j,h,key=pw()){
  z <- tryCatch(callpy(list(path=files[j],password=key,page=h)),error=function(e)NULL)
  if(is.null(z)){showNotification("No se pudo abrir el PDF. Verifique la contrase\u00f1a y el acceso.",type="error");return(FALSE)}
  if(j!=k()) gen(gen()+1)
  k(j);pg(h);pic(z);pw(key);TRUE
 }
~~~

### Show the password prompt and viewer

After a successful load the browser displays the viewer and reading controls. The inline JavaScript changes the image width for zoom and requests fullscreen for the viewer. Zoom changes display size only.

~~~r
 output$main <- renderUI({
  if(is.null(pw())) return(tags$section(h4("Acceso a los informes"),passwordInput("key","Contrase\u00f1a de los PDF"),actionButton("open","Abrir",class="btn-primary")))
  div(class="layout",tags$section(div(class="bar",actionButton("back","\u2039"),textOutput("page",inline=TRUE),actionButton("forward","\u203a"),
   tags$label("Zoom"),tags$input(type="range",min=75,max=350,value=100,oninput="document.getElementById('viewer').style.setProperty('--zoom',this.value+'%')"),
   tags$button(class="btn btn-default",onclick="document.getElementById('viewer').requestFullscreen()","Ampliar")),
   div(id="viewer",class="scroll",style="background:white",uiOutput("image"))),
   tags$section(div(class="bar",actionButton("prev","\u2039 ECG"),actionButton("nextid","ECG \u203a"),actionButton("draft","Guardar borrador"),actionButton("done","Guardar y avanzar",class="btn-primary")),
   div(class="scroll",id="fields",uiOutput("form"))))
 })
~~~

### Update progress and navigate pages

The status counts saved complete readings. The image is a PNG data URL. Page arrows check bounds and stay within the same report.

~~~r
 observeEvent(input$open,showpage(1,1,req(input$key)))
 output$status <- renderText({req(pw());revn();paste(ids[k()], " \u00b7 ",readrec(ids[k()])$estado %||% "Pendiente"," \u00b7 ",sum(sapply(ids,function(id)identical(readrec(id)$estado,"Completo"))),"/",length(ids),"completos")})
 output$page <- renderText(paste("P\u00e1gina",pg(),"de",req(pic())$n))
 output$image <- renderUI(tags$img(id="trace",style="width:var(--zoom,100%)",src=paste0("data:image/png;base64,",req(pic())$img)))
 observeEvent(input$back,if(pg()>1)showpage(k(),pg()-1))
 observeEvent(input$forward,if(pg()<pic()$n)showpage(k(),pg()+1))
~~~

### Generate the form

The form starts at field 2 because field 1 comes from the filename. Numeric controls collect measurements. Checkboxes permit several findings. Dropdowns accept one response. Saved values populate the controls when a reader returns.

~~~r
 fid <- function(i)paste0("f",gen(),"_",i)
 output$form <- renderUI({
  req(pw()); x <- readrec(ids[k()])
  tagList(tags$script("document.getElementById('fields').scrollTop=0;"),strong(ids[k()]),lapply(2:28,function(i){
   lab <- if(i<=26)schema[[i]][1] else c("Extras\u00edstoles supraventriculares en 30 s","Extras\u00edstoles ventriculares en 30 s")[i-26]
   v <- x[[nm[i]]]
   tagList(switch(as.character(i),"2"=h4("Registro y Kardia"),"6"=h4("Ritmo y mediciones"),"13"=h4("Hallazgos"),"23"=h4("Pausas y ectopia"),"27"=h4("Carga opcional")),
   if(i %in% nums)numericInput(fid(i),lab,v %||% NA_real_,min=0)
   else if(i %in% multi) checkboxGroupInput(fid(i),lab,opts[[i]],selected=v)
   else selectInput(fid(i),lab,c("Seleccione..."="",opts[[i]]),selected=v %||% "",selectize=FALSE))
  }),helpText("Deje en blanco lo no evaluable. Al cambiar de ECG se guarda el borrador."))
 })
~~~

### Validate and save a version

Completion requires electrode location and quality. Quality code 3 allows a missing conclusion. Other quality codes require a conclusion. The app checks for negative measurements and conflicting zero selections. It writes a temporary RDS file before renaming it. Earlier versions remain on disk. This workflow assumes a single writer.

~~~r
 saveit <- function(done=FALSE){
  req(pw(),!is.null(input[[fid(2)]]))
  x <- setNames(lapply(2:28,function(i)input[[fid(i)]]),nm[2:28])
  fail <- function(msg){showNotification(msg,type="error");FALSE}
  for(i in nums)if(isTRUE(x[[nm[i]]]<0))return(fail("Revise los valores negativos."))
  for(i in multi) {v <- x[[nm[i]]];if(length(v)>1 && "0"%in%v)return(fail(paste("Revise la opci\u00f3n 0 en",schema[[i]][1])))}
  if(done && (!nzchar(x$calidad %||% "")||!nzchar(x$tercer_electrodo)||(x$calidad!="3"&&!nzchar(x$conclusion %||% ""))))return(fail("Indique electrodo, calidad y, si es interpretable, conclusi\u00f3n."))
  id <- ids[k()];old <- readrec(id)
  if(!done && identical(old[nm[2:28]],x))return(TRUE)
  x$estado <- if(done)"Completo" else "Borrador"
  tmp <- tempfile(tmpdir=dest)
  saveRDS(x,tmp)
  if(!file.rename(tmp,file.path(dest,paste0(id,"_",format(Sys.time(),"%Y%m%d%H%M%OS6") |> gsub(pattern="\\.",replacement="",x=_),".rds"))))return(fail("No se pudo guardar."))
  revn(revn()+1);TRUE
 }
~~~

### Save before switching reports

A zero step saves a draft. The other steps save before moving within bounds. At the last report the reader stays on that report. Export reads saved versions only, so save current edits before downloading or closing.

~~~r
 move <- function(delta,done=FALSE){
  j <- k()+delta
  if(saveit(done)){
   showNotification("Guardado",duration=2)
   if(delta!=0 && j %in% seq_along(ids))showpage(j,1)
  }
 }
 observeEvent(input$prev,move(-1))
 observeEvent(input$nextid,move(1))
 observeEvent(input$draft,move(0))
 observeEvent(input$done,move(1,TRUE))
 output$xlsx <- downloadHandler(filename="Lecturas.xlsx",content=function(file){req(pw());export(file)})
}
~~~

### Create the application

Shiny combines the interface with the per-session server function.

~~~r
shinyApp(ui,server)

~~~

## helper.py

### Load dependencies

PDFium opens encrypted reports. Pillow encodes the raster image. openpyxl creates the workbook.

~~~python
import sys,json,io,base64
from pathlib import Path
import pypdfium2 as pdf
import openpyxl as xl
from openpyxl.styles import Font,PatternFill
from openpyxl.utils import get_column_letter
root=Path(__file__).resolve().parent
~~~

### Render one page

The interface numbers pages from one and PDFium indexes from zero. Scale 3 gives 216 pixels per inch for standard PDF units. Rendering cannot restore detail missing from a scan. The PNG is encoded in memory for the return trip to R.

~~~python
def render(d):
    with pdf.PdfDocument(d['path'],password=d['password']) as doc:
        page=doc[int(d['page'])-1]
        b=io.BytesIO()
        page.render(scale=3).to_pil().save(b,'PNG')
        return dict(n=len(doc),img=base64.b64encode(b.getvalue()).decode())
~~~

### Write Excel sheets

Lecturas stores the first column as text to preserve identifiers. Diccionario contains labels and options. Both sheets freeze the first row and column and support filters.

~~~python
def export(d):
    w=xl.Workbook()
    s=w.active
    s.title='Lecturas'
    s.append(d['names'])
    for r in d['rows']:
        s.append(r)
        s.cell(s.max_row,1).data_type='s'
        s.cell(s.max_row,1).number_format='@'
    a=w.create_sheet('Diccionario')
    a.append(['Variable','Campo','Opción / definición'])
    for row in d['dict']:a.append(row)
    for sheet in w:
        sheet.freeze_panes='B2'
        sheet.auto_filter.ref=sheet.dimensions
        for c in sheet[1]:
            c.font=Font(color='FFFFFF',bold=True)
            c.fill=PatternFill('solid',fgColor='115E59')
            sheet.column_dimensions[c.column_letter].width=([34,54,110][c.column-1] if sheet==a else max(18,len(c.value)+4))
    w.save(d['out'])
    return dict(ok=True)
~~~

### Dispatch one request

A path selects PDF rendering. Other requests create a workbook. Errors produce a generic response without returning document contents.

~~~python
if __name__=='__main__':
    try:
        d=json.loads(sys.stdin.buffer.readline())
        print(json.dumps(render(d) if 'path' in d else export(d)))
    except Exception:
        print('{"error":true}')

~~~

## requirements.txt

### Install Python libraries

Install this list in the interpreter selected by KARDIA_PYTHON. R also requires shiny, jsonlite and processx.

~~~text
openpyxl
pypdfium2
Pillow
~~~

## .gitignore

### Keep data out of version control

The allowlist limits which new files Git normally shows. It cannot protect files already tracked or deliberately force-added. Keep study data outside the checkout.

~~~text
*
!/.gitignore
!/app.R
!/helper.py
!/schema.json
!/Iniciar.cmd
!/LEEME.txt
!/README.md
!/requirements.txt
!/ANNOTATED_CODE.md
~~~

## schema.json

### Field reference

Position | Export name | Source field
---|---|---
1 | `registro_ensanut` | REGISTRO ENSANUT
2 | `tercer_electrodo` | TERCER ELECTRODO
3 | `calidad` | CALIDAD
4 | `interpretacion_kardia` | INTERPRETACION POR KARDIA
5 | `fc_kardia` | FC KARDIA (lpm)
6 | `ritmo` | RITMO
7 | `fc` | FRECUENCIA CARDIACA (lpm)
8 | `eje_qrs` | EJE ELECTRICO DEL COMPLEJO QRS (grados)
9 | `pr_ms` | INTERVALO PR (ms)
10 | `qrs_ms` | COMPLEJO QRS (ms)
11 | `qt_ms` | INTERVALO QT (ms)
12 | `qtc_fridericia_ms` | INTERVALO QTc (FRIDERICIA) (ms)
13 | `hvi` | POSIBLE HIPERTROFIA VENTRICULAR IZQUIERDA
14 | `hvd` | POSIBLE HIPERTROFIA VENTRICULAR DERECHA?
15 | `cai` | POSIBLE CRECIMIENTO AURICULAR IZQUIERDO?
16 | `cad` | POSIBLE CRECIMIENTO AURICULAR DERECHO?
17 | `repolarizacion` | TRASTORNO EN REPOLARIZACION
18 | `depresion_st` | DEPRESION DEL SEGMENTO ST
19 | `elevacion_st` | ELEVACION DEL SEGMENTO ST
20 | `ondas_q` | ONDAS Q PATOLOGICAS
21 | `conduccion_iv` | ALTERACION EN CONDUCCION INTRAVENTRICULAR
22 | `conduccion_av` | ALTERACION EN CONDUCCION AURICULOVENTRICULAR
23 | `pausas` | PAUSAS "SIGNIFICATIVAS"
24 | `ectopia_sv` | ECTOPIA SUPRAVENTRICULAR
25 | `ectopia_v` | ECTOPIA VENTRICULAR
26 | `conclusion` | CONCLUSION
27 | `conteo_sv_30s` | SV count in 30 seconds
28 | `conteo_v_30s` | Ventricular count in 30 seconds
29 | `carga_sv_pct` | SV burden (%)
30 | `carga_v_pct` | Ventricular burden (%)
31 | `estado` | Reading status

### Complete option definitions

Formatting below expands the JSON for readability. Review the uncoded right ventricular and ST depression options, repeated repolarization descriptions and gaps in ectopy codes before analysis.

~~~json
[
  [
    "REGISTRO ENSANUT"
  ],
  [
    "TERCER ELECTRODO",
    "0 RODILLA",
    "1 PIE/PIERNA"
  ],
  [
    "CALIDAD",
    "0 óptima (interpretable) (30 segundos de línea basal estable con ondas nítidas sin artefactos ni movimientos)",
    "1 adecuada (interpretable) (>20 segundos de línea basal inestable con ondas definidas pero no nítidas, poca ondulación respiratoria que no distorsiona sus componentes, sin artefactos)",
    "2 inadecuada (interpretable) (al menos 10 segundos de línea basal inestable, ondas definidas pero no nítidas, marcada ondulación respiratoria de línea de base que no distorsiona sus componentes, artefactos menores como temblor o radiofrecuencia)",
    "3 deficiente (no interpretable) (calidad de registro no intepretable por marcado inestabilidad de línea de base, movimiento, artefactos, pérdida de señal)"
  ],
  [
    "INTERPRETACION POR KARDIA",
    "0 posible fibrilación auricular",
    "1 bradicardia (<50 lpm)",
    "2 normal (50-100 lpm)",
    "3 taquicardia (>100 lpm)",
    "4 sin clasificar",
    "5 ilegible"
  ],
  [
    "FC KARDIA (lpm)"
  ],
  [
    "RITMO",
    "0 sinusal",
    "1 fibrilación auricular",
    "2 bradicardia sinusal",
    "3 taquicardia sinusal",
    "4 ritmo auricular migratorio",
    "5 ritmo nodal",
    "6 ritmo idioventricular",
    "7 arritmia sinusal respirofásica",
    "8 taquicardia auricular multifocal"
  ],
  [
    "FRECUENCIA CARDIACA (lpm)"
  ],
  [
    "EJE ELECTRICO DEL COMPLEJO QRS (grados)",
    "0 normal = de -29° a +119",
    "1 desviado a la izquierda (de -30° a -89°)",
    "2 desviado a la derecha (de +120° a +179°)",
    "3 desviado a extrema derecha o indeterminado (de -90° a -179°)"
  ],
  [
    "INTERVALO PR (ms)"
  ],
  [
    "COMPLEJO QRS (ms)"
  ],
  [
    "INTERVALO QT (ms)"
  ],
  [
    "INTERVALO QTc (FRIDERICIA) (ms)"
  ],
  [
    "POSIBLE HIPERTROFIA VENTRICULAR IZQUIERDA",
    "0 ausente = normal",
    "1 posible = criterio de onda R en AvL >11 mm o >16 mm con hemibloqueo anterior",
    "2 posible = criterio Romhilt-Estes onda R o S >20 mm"
  ],
  [
    "POSIBLE HIPERTROFIA VENTRICULAR DERECHA?",
    "onda S prominentes D1-D2-D3",
    "patrón qR en AvR (onda R >5 mm)"
  ],
  [
    "POSIBLE CRECIMIENTO AURICULAR IZQUIERDO?",
    "0 ausente = normal",
    "1 posible (onda P \"ancha\" en DII > 2.5 mm con patrón mitrale)"
  ],
  [
    "POSIBLE CRECIMIENTO AURICULAR DERECHO?",
    "0 ausente = normal",
    "1 posible (onda P \"picuda\" en DII > 2.5 mm)"
  ],
  [
    "TRASTORNO EN REPOLARIZACION",
    "0 ausente = normal",
    "1 negativas asimétricas derivaciones laterales",
    "2 negativas asimétricas derivaciones inferiores",
    "3 negativas asimétricas derivaciones inferiores y laterales",
    "4 negativas simétricas derivaciones laterales",
    "5 negativas simétricas derivaciones inferiores",
    "6 negativas asimétricas derivaciones inferiores y laterales"
  ],
  [
    "DEPRESION DEL SEGMENTO ST",
    "0 ausente = normal",
    "1 pendiente horizontal derivaciones laterales",
    "2 pendiente horizontal derivaciones inferiores",
    "3 pendiente ascendente derivaciones laterales",
    "4 pendiente ascendente derivaciones inferiores",
    "5 pendiente descendente derivaciones inferiores",
    "6  pendiente descendente derivaciones laterales",
    "combinaciones inferiores y laterales"
  ],
  [
    "ELEVACION DEL SEGMENTO ST",
    "0 ausente = normal",
    "1 repolarización precoz derivaciones inferiores",
    "2 repolarización precoz derivaciones laterales",
    "3 repolarización precoz derivaciones inferiores y laterales",
    "4 posible patrón pericardítico difuso",
    "5 sin clara posible etiología? (pudiera ser por HVI, aneurisma, STEMI)"
  ],
  [
    "ONDAS Q PATOLOGICAS",
    "0 ausente = normal",
    "1 dos derivaciones inferiores",
    "2 tres derivaciones inferiores",
    "3 derivaciones laterales"
  ],
  [
    "ALTERACION EN CONDUCCION INTRAVENTRICULAR",
    "0 ausente = normal",
    "1 bloqueo incompleto de la rama derecha del haz de His",
    "2 bloqueo completo de la rama derecha del haz de His",
    "3 bloqueo del fascículo anterior de la rama izquierda del haz de His",
    "4 bloqueo del fascículo posterior de la rama izquierda del haz de His",
    "5 bloqueo de la rama izquierda del haz de His"
  ],
  [
    "ALTERACION EN CONDUCCION AURICULOVENTRICULAR",
    "0 ausente = normal",
    "1 bloqueo auriculoventricular de 1° grado",
    "2 bloqueo auriculoventricular de 2° grado tipo Mobitz I",
    "3 bloqueo auriculoventricular de 2° grado tipo Mobitz II",
    "4 bloqueo auriculoventricular de 3° grado"
  ],
  [
    "PAUSAS \"SIGNIFICATIVAS\"",
    "0 ausentes = (<2 seg)",
    "1 postextrasístolica 2-3 seg",
    "2 postextrasístolica >3 seg",
    "3 no postextrasístolica 2-3 seg",
    "4 no postextrasístolica >3seg",
    "5 única",
    "6 múltiples (2 o mas)"
  ],
  [
    "ECTOPIA SUPRAVENTRICULAR",
    "0 ausente = normal",
    "1 dos o menos",
    "2 tres a cinco",
    "3 más de 5",
    "4 monomórficas",
    "5 polimórficas",
    "6 aisladas",
    "7 bigeminadas (secuencia de 3 consecutivas)",
    "8 trigeminadas (secuencia de 3 consecutivas)",
    "9 dupletas",
    "11 tripletas",
    "12 salva de taquicardia auricular (4 o más)",
    "Estimación de carga en 24 hrs (conteo de extrasístoles totales en 30 segundos multiplicado por 2 dividido entre la FC estimada en 1 minutos multiplicado por cien)"
  ],
  [
    "ECTOPIA VENTRICULAR",
    "0 ausente = normal",
    "1 dos o menos",
    "2 tres a cinco",
    "3 más de 5",
    "4 monomórficas",
    "5 polimórficas",
    "6 aisladas",
    "7 bigeminadas (secuencia de 3 consecutivas)",
    "8 trigeminadas (secuencia de 3 consecutivas)",
    "10 dupletas",
    "11 salva de taquicardia ventricular no sostenida (tripleta)",
    "12 salva de taquicardia ventricular no sostenida (4 o más)",
    "Estimación de carga en 24 hrs (conteo de extrasístoles totales en 30 segundos multiplicado por 2 dividido entre la FC estimada en 1 minutos multiplicado por cien)"
  ],
  [
    "CONCLUSION",
    "0 electrocardiograma normal",
    "1 electrocardiograma anormal"
  ]
]
~~~
