if(!l10n_info()[["UTF-8"]]) Sys.setlocale("LC_CTYPE","English_United States.utf8")
library(shiny)
py <- Sys.getenv("KARDIA_PYTHON",file.path(Sys.getenv("USERPROFILE"),".cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe"))
src <- Sys.getenv("KARDIA_SOURCE",file.path("..","Kardia"))
dest <- Sys.getenv("KARDIA_DATA",file.path(Sys.getenv("LOCALAPPDATA"),"KardiaPilot"))
dir.create(dest,recursive=TRUE,showWarnings=FALSE)
files <- list.files(src,"^[[:alnum:]_-]+[.]pdf$",full.names=TRUE,ignore.case=TRUE)
ids <- tools::file_path_sans_ext(basename(files))
stopifnot(length(ids)>0,!anyDuplicated(tolower(ids)))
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
readrec <- function(id){
 f <- list.files(dest,paste0("^",id,"_[0-9]+[.]rds$"),full.names=TRUE)
 if(length(f)) readRDS(tail(f,1)) else list()
}
dictionary <- list()
for(i in 1:26) for(v in if(length(schema[[i]])>1) schema[[i]][-1] else "Entrada directa")
 dictionary <- append(dictionary,list(c(nm[i],schema[[i]][1],v)))
for(i in 27:31) dictionary <- append(dictionary,list(c(nm[i],"Piloto",if(i<=28)"N\u00famero de extras\u00edstoles en 30 s" else if(i<=30)"100 * 2 * conteo / FC del lector" else "Pendiente / Borrador / Completo")))
dictionary <- append(dictionary,list(c("General","Selecci\u00f3n m\u00faltiple","Separador |. Sin c\u00f3digo se conserva el texto. Celda vac\u00eda = sin dato.")))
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
"%||%" <- function(x,y) if(is.null(x)) y else x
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
server <- function(input,output,session){
 k <- reactiveVal(1L); pg <- reactiveVal(1L); pic <- reactiveVal(); pw <- reactiveVal()
 revn <- reactiveVal(0); gen <- reactiveVal(0)
 showpage <- function(j,h,key=pw()){
  z <- tryCatch(callpy(list(path=files[j],password=key,page=h)),error=function(e)NULL)
  if(is.null(z)){showNotification("No se pudo abrir el PDF. Verifique la contrase\u00f1a y el acceso.",type="error");return(FALSE)}
  if(j!=k()) gen(gen()+1)
  k(j);pg(h);pic(z);pw(key);TRUE
 }
 output$main <- renderUI({
  if(is.null(pw())) return(tags$section(h4("Acceso a los informes"),passwordInput("key","Contrase\u00f1a de los PDF"),actionButton("open","Abrir",class="btn-primary")))
  div(class="layout",tags$section(div(class="bar",actionButton("back","\u2039"),textOutput("page",inline=TRUE),actionButton("forward","\u203a"),
   tags$label("Zoom"),tags$input(type="range",min=75,max=350,value=100,oninput="document.getElementById('viewer').style.setProperty('--zoom',this.value+'%')"),
   tags$button(class="btn btn-default",onclick="document.getElementById('viewer').requestFullscreen()","Ampliar")),
   div(id="viewer",class="scroll",style="background:white",uiOutput("image"))),
   tags$section(div(class="bar",actionButton("prev","\u2039 ECG"),actionButton("nextid","ECG \u203a"),actionButton("draft","Guardar borrador"),actionButton("done","Guardar y avanzar",class="btn-primary")),
   div(class="scroll",id="fields",uiOutput("form"))))
 })
 observeEvent(input$open,showpage(1,1,req(input$key)))
 output$status <- renderText({req(pw());revn();paste(ids[k()], " \u00b7 ",readrec(ids[k()])$estado %||% "Pendiente"," \u00b7 ",sum(sapply(ids,function(id)identical(readrec(id)$estado,"Completo"))),"/",length(ids),"completos")})
 output$page <- renderText(paste("P\u00e1gina",pg(),"de",req(pic())$n))
 output$image <- renderUI(tags$img(id="trace",style="width:var(--zoom,100%)",src=paste0("data:image/png;base64,",req(pic())$img)))
 observeEvent(input$back,if(pg()>1)showpage(k(),pg()-1))
 observeEvent(input$forward,if(pg()<pic()$n)showpage(k(),pg()+1))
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
shinyApp(ui,server)

