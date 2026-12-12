# Cuando un servicio no responde, lo que sube es el error crudo de GDAL o el de
# download.file: "Cannot open data source" y poco mas. No dice que capa se
# estaba pidiendo ni a que servidor, que es justo lo que hace falta para saber
# si el problema es de uno o es ajeno. Estas dos funciones lo traducen a un
# mensaje que si lo dice, y dejan el original al final por si el motivo era otro.
falla_de_servicio <- function(capa, url, accion, detalle = NULL,
                              causa = "The server may be down or the layer may have changed.",
                              intentos = 1L) {
  # El prefijo "WFS:" que GDAL necesita en la URL no es parte del servidor.
  servidor <- sub("^WFS:", "", url)
  servidor <- sub("^(https?://[^/?#]+).*", "\\1", servidor)
  despues <- if (intentos > 1) glue::glue(" after {intentos} attempts") else ""
  mensaje <- glue::glue("Could not {accion} the layer '{capa}' from {servidor}{despues}.")
  # La especulacion sirve cuando no hay nada mejor, pero estorba cuando si lo
  # hay: quien la pasa en NULL es porque ya tiene la causa real y no quiere que
  # el mensaje diga "puede estar caido" arriba de un detalle que dice otra cosa.
  if (!is.null(causa)) mensaje <- glue::glue("{mensaje} {causa}")
  # El error original va al final, pero solo cuando lo hay: si el fallo lo
  # detecto el paquete, la causa ya esta dicha y repetirla no aporta.
  if (!is.null(detalle)) mensaje <- glue::glue("{mensaje}\nDetails: {detalle}")
  stop(mensaje, call. = FALSE)
}

descarga_o_falla <- function(expr, capa, url, accion = "read", intentos = 1L) {
  # GDAL y download.file suelen decir la causa real en un warning -"SSL
  # certificate problem: unable to get local issuer certificate", "Timeout of N
  # seconds was reached"- y recien despues tirar un error generico que no la
  # menciona: "Cannot open ...; Check connection parameters". Quedarse solo con
  # el error deja al usuario buscando un servidor caido cuando el problema
  # puede ser, por ejemplo, que a ese servidor le falta la cadena de
  # certificados. Por eso los avisos se copian y se suman al detalle.
  #
  # Se juntan en un entorno de esta llamada: el manejador escribe ahi, sin
  # asignar hacia la funcion de afuera, que a simple vista se confunde con
  # escribir en el entorno global, y eso CRAN no lo permite.
  avisos <- new.env(parent = emptyenv())
  avisos$textos <- character()
  # expr llega sin evaluar y se fuerza aca adentro, de modo que el fallo ocurra
  # dentro del tryCatch. Se atrapan errores y no warnings: los handlers de
  # tryCatch son de salida, asi que un warning recuperable de GDAL abortaria la
  # lectura y perderia un objeto valido. withCallingHandlers no tiene ese
  # problema, y aca ademas no se llama a invokeRestart("muffleWarning"): el
  # aviso se copia y sigue su camino, para que la lectura que igual funciona no
  # pierda los avisos que el usuario tendria que ver.
  tryCatch(
    withCallingHandlers(force(expr),
                        warning = function(w) {
                          avisos$textos <- c(avisos$textos, conditionMessage(w))
                        }),
    error = function(e) {
      original <- conditionMessage(e)
      # Con options(warn = 2) el aviso ya viene adentro del error, y GDAL a
      # veces repite el suyo palabra por palabra: se descarta lo que ya este
      # dicho. La comparacion es literal a proposito, porque los mensajes traen
      # rutas y comillas que como expresion regular no significarian lo mismo.
      textos <- unique(avisos$textos)
      textos <- textos[!vapply(textos, grepl, logical(1), x = original, fixed = TRUE)]
      # Un fallo puede venir detras de cientos de avisos distintos, y volcarlos
      # todos convierte el error en algo que nadie lee. Con los primeros alcanza
      # para saber que paso; el resto se cuenta.
      # Un fallo puede venir detras de muchos avisos distintos, y volcarlos todos
      # convierte el error en algo que nadie lee; ademas stop() corta el mensaje
      # a 8190 caracteres, asi que de nada sirve pasarse. En los fallos reales
      # medidos -certificado, capa inexistente, host que no resuelve- GDAL emite
      # uno solo, de modo que este tope casi nunca entra en juego.
      tope <- 5L
      if (length(textos) > tope) {
        textos <- c(textos[seq_len(tope)],
                    glue::glue("... and {length(textos) - tope} more warnings"))
      }
      detalle <- paste(c(original, textos), collapse = "\n")
      # Si hay aviso, hay causa dicha, y la frase generica sobra: pasarla igual
      # deja el mensaje contradiciendose solo -"el servidor puede estar caido"
      # arriba de "SSL certificate problem"-. La decision es por si hay aviso o
      # no, no por lo que el aviso diga: los textos cambian entre versiones de
      # GDAL y entre idiomas, y no se puede colgar de ahi el comportamiento.
      if (length(textos)) falla_de_servicio(capa, url, accion, detalle, causa = NULL,
                                            intentos = intentos)
      else falla_de_servicio(capa, url, accion, detalle, intentos = intentos)
    })
}

#' Load an Official Geographic Layer of Uruguay
#'
#' Downloads or reads an official geographic layer of Uruguay from the server
#' of the institution that publishes it, and returns it as an \code{sf} object.
#' The layers available are listed in \code{\link{metadata}}.
#'
#' @family service
#' @param c Define the geometries to download: may be: "Departamentos", "Secciones", "Zonas", etc. View(metadata) for details.
#' @param crs Define the Coordinate Reference Systems you want the output, default 32721
#' @param folder Folder where are the files download if formato == "zip" in metadata. Default tempdir()
#' @param make_valid Logical. With \code{TRUE}, the default, the geometries that
#'   are invalid as published are repaired with \code{sf::st_make_valid()}, and a
#'   message says how many were repaired; any that cannot be repaired are left as
#'   they are, with a warning. Invalid means rejected by either of the two
#'   geometry engines \code{sf} uses: GEOS, which flags a ring that crosses
#'   itself, or s2, which also rejects a repeated vertex. Repeated vertices are
#'   removed before the repair, because with GEOS older than 3.10
#'   \code{sf::st_make_valid()} can leave them in place. Curved geometries,
#'   which neither engine can evaluate, and geometry collections are left as
#'   they are. With \code{FALSE}
#'   the geometries are neither checked nor repaired: apart from the
#'   transformation to \code{crs}, they are returned as the server publishes them.
#' @param cache Logical. With \code{TRUE}, the layer is saved in the cache
#'   folder of the user the first time it is loaded, and read from there
#'   afterwards; see Details. The default is \code{FALSE}, or the value of
#'   \code{options(geouy.cache = )}.
#' @param refresh Logical. With \code{cache = TRUE}, \code{TRUE} downloads the
#'   layer again and replaces the saved copy; if the download fails, it is an
#'   error and the copy is kept. It has no effect without \code{cache}.
#' @details Reading a layer from a web service, or downloading its zip file, is
#'   retried when it fails: up to three attempts in all, waiting 5 and then 10
#'   seconds, with a message before each new attempt. Failures that waiting
#'   cannot fix, such as a layer that does not exist (HTTP 404) or a broken
#'   certificate, are not retried. \code{options(geouy.attempts = 1)} turns this
#'   off; \code{geouy.attempts} and \code{geouy.retry_wait} set the number of
#'   attempts and the first wait, in seconds, which doubles after each attempt
#'   up to 30 seconds (a longer first wait is kept as it is). While
#'   \code{R CMD check} runs, the default is a single attempt, so that a server
#'   that is down does not make the check slower.
#'
#'   With \code{cache = TRUE}, the layer is saved in
#'   \code{tools::R_user_dir("geouy", "cache")}, or in the folder given in
#'   \code{options(geouy.cache_dir = )}, as it was read from the server:
#'   \code{crs} and \code{make_valid} apply to the copy as they do to the
#'   downloaded layer. A layer made of several, such as \code{Calles}, is saved
#'   already joined. A layer that comes back without features, or with one of
#'   its parts empty, is not saved: if there is a saved copy, it counts as a
#'   failed download (see below); if there is none, it is returned as it came.
#'   If the copy cannot be saved, a warning says so and the layer is returned
#'   anyway.
#'
#'   While the copy is less than 30 days old, \code{load_geouy()} reads it
#'   instead of asking the server, also without an internet connection, and a
#'   message says when it was saved. \code{options(geouy.cache_days = )}
#'   changes the number of days, and with \code{Inf} the copy never expires.
#'   After that, the layer is downloaded again and the copy is replaced; if
#'   the download fails, the old copy is used, with a warning. An expired copy
#'   is kept for that purpose until it was saved more than 90 days ago, or
#'   more than the days of \code{geouy.cache_days} if that is more, and then
#'   deleted; with \code{Inf} it is never deleted. A copy is only
#'   used if \code{\link{metadata}} defines the layer as when it was saved
#'   (its address, CRS, encoding and declared columns), and if the checksum of
#'   its data is the one recorded when it was saved.
#'   \code{\link{cache_geouy}()} lists the saved copies and
#'   \code{\link{clear_cache_geouy}()} deletes them.
#' @importFrom curl has_internet
#' @importFrom sf st_read st_transform st_make_valid
#' @importFrom glue glue
#' @importFrom utils download.file unzip
#' @keywords IDE MIDES INE
#' @return An \code{sf} object with the features of the layer \code{c} and all its
#'   columns, in the CRS given by \code{crs}.
#' @export
#' @examples
#'\donttest{
#' # The departments as published by the INE, a zip file of about 2 MB.
#' deptos <- try(load_geouy(c = "Deptos"), silent = TRUE)
#' if (inherits(deptos, "try-error")) message(deptos) else head(deptos)
#'}

load_geouy <- function(c, crs = 32721, folder = tempdir(), make_valid = TRUE,
                       cache = getOption("geouy.cache", FALSE), refresh = FALSE){
  x <- geouy::metadata 
  # mustWork = FALSE: la carpeta puede no existir todavia -se crea mas abajo,
  # si hace falta bajar-, y sin esto cada llamada avisaba que no existe.
  folder <- normalizePath(folder, "/", mustWork = FALSE)
  # Sin try(): envolver un stop() propio en try() lo atrapa, la funcion sigue
  # con el nombre equivocado y el usuario termina viendo "argumento tiene
  # longitud cero" unas lineas mas abajo, cuando el filtro no deja ninguna fila.
  #
  # El length(c) != 1 entra en la misma guarda y con el mismo mensaje, sin
  # agregar uno nuevo. Es por un caso peor que el nombre equivocado: con dos
  # capas, la condicion del if fallaba por longitud, el try() se tragaba ese
  # error tambien, y el filtro de abajo reciclaba y dejaba UNA de las dos. O
  # sea que load_geouy(c("Peajes", "Rutas")) bajaba Rutas sin avisar nada.
  if (length(c) != 1 || !c %in% x$capa) {
    stop("The name of the geometry you will load is not correct. Verify in the metadata file")
  }
  x <- x[x$capa == c,]
  es_zip <- x$formato %in% c("zip", "zip a")
  if (es_zip && (!is.character(folder) | length(folder) != 1)) {
    stop(glue::glue("You must enter a valid directory..."))
  }
  if (!isTRUE(cache) && !isFALSE(cache)) stop("cache must be TRUE or FALSE.", call. = FALSE)
  if (!isTRUE(refresh) && !isFALSE(refresh)) stop("refresh must be TRUE or FALSE.", call. = FALSE)
  # Con cache, la capa puede salir de la copia guardada sin pasar por la red;
  # la logica esta en cache.R. Sin cache, que es lo que pasa por omision, todo
  # sigue como antes. Cuando la cache decide bajar, tiene que ser una descarga
  # de verdad: un zip que quedo en la carpeta de antes no es la capa de hoy.
  a <- if (cache) {
    cargar_con_cache(x, function() bajar_capa(x, folder, de_nuevo = TRUE), refresh)
  } else {
    bajar_capa(x, folder)
  }
  # Antes de transformar: se valida en el CRS en que se publico la capa, que es
  # donde el organismo la dibujo.
  if (isTRUE(make_valid)) a <- sanear(a, c)
  a <- a %>% sf::st_transform(crs)
  return(a)
}

# Trae la capa del servidor: baja y descomprime el zip, o lee el servicio. Lo
# que devuelve es la capa tal como se publico, sin reparar ni transformar. Esta
# aparte de load_geouy() para que la cache pueda decidir si hace falta llamarla.
#
# Un zip que ya esta en la carpeta no se vuelve a bajar, como siempre. Con
# de_nuevo = TRUE si: lo pide la cache, que si no fecharia como de hoy una
# copia hecha con un zip de quien sabe cuando.
bajar_capa <- function(x, folder, de_nuevo = FALSE) {
  c <- x$capa
  enco <- x$enc
  es_zip <- x$formato %in% c("zip", "zip a")
  # La carpeta se valida antes de mirar la conexion: es un error del lado del
  # usuario, y sin red quedaba tapado por "No internet access detected". Va
  # aca y no en load_geouy() porque solo hace falta para bajar: con una copia
  # en la cache no se necesita ni se crea.
  if (es_zip) {
    # download ----
    # Mismo caso que en tiles_geouy(): el try() tapaba tanto "ya existe" como
    # "no se puede crear". Pasandole un archivo en vez de un directorio, la
    # descarga fallaba despues y el mensaje culpaba al servidor. Se reusa el
    # mensaje de la guarda de load_geouy(), sin agregar uno nuevo.
    if (!dir.exists(folder)) {
      suppressWarnings(dir.create(folder, recursive = TRUE))
      if (!dir.exists(folder)) stop(glue::glue("You must enter a valid directory..."))
    }
    # Una carpeta donde no se puede escribir es un problema de aca, no del
    # servidor: sin esta guarda se reintentaba la descarga y el error lo
    # culpaba a el.
    if (file.access(folder, 2) != 0) stop(glue::glue("You must enter a valid directory..."))
  }
  if (!has_internet()) {
    stop("No internet access detected. Please check your connection.", call. = FALSE)
  }
  if (es_zip) {
    f = glue::glue("{folder}/{x$capa}.zip")
    if (de_nuevo || !file.exists(f)) {
      message(glue::glue("Trying to download {x$capa}..."))
      # El reintento en modo "a" (append) sobre el mismo archivo no aportaba
      # nada -pedia otra vez la misma URL- y ademas es peligroso: cuando el
      # servidor no responde, download.file() con mode = "a" aborta R con un
      # segfault, que ningun try() del usuario puede recuperar. Con mode = "wb"
      # el fallo es un error normal, que si se puede manejar.
      # Se baja a un temporal y se renombra al final: si la descarga falla a
      # mitad de camino, un zip incompleto con el nombre definitivo haria que
      # la proxima llamada lo diera por bajado. download.file() puede fallar
      # tambien devolviendo un estado distinto de 0, sin error.
      parcial <- paste0(f, ".parcial")
      tryCatch(
        con_reintentos(function() {
          estado <- bajar_archivo(x$url, parcial)
          if (!identical(as.integer(estado), 0L)) {
            stop(glue::glue("download.file() returned status {estado}."))
          }
          estado
        }, c, x$url, accion = "download"),
        error = function(e) {
          unlink(parcial)
          stop(e)
        })
      if (!renombrar(parcial, f)) {
        unlink(parcial)
        stop(glue::glue("The zip of '{c}' was downloaded, but could not be saved in {folder}."),
             call. = FALSE)
      }
    }
    # Hay que mirar lo que el unzip extrajo, y no barrer la carpeta entera. Si
    # lo que se bajo no era un zip -por ejemplo, una pagina de error servida con
    # codigo 200-, unzip() no da error: avisa con un warning y devuelve NULL.
    # El barrido entonces encontraba el shapefile de OTRA capa descargada antes
    # en la misma carpeta, que por omision es tempdir() y se comparte entre
    # llamadas, y load_geouy() devolvia esos datos como si fueran los pedidos,
    # sin avisar nada.
    extraidos <- descarga_o_falla(utils::unzip(f, exdir = folder),
                                  c, x$url, accion = "unzip")
    archivo <- extraidos[grepl("\\.shp$", extraidos, ignore.case = TRUE)]
    if (length(archivo) == 0) {
      # El archivo que no sirve se borra: si queda, la comprobacion de mas
      # arriba saltea la descarga y todas las llamadas siguientes fallan igual.
      unlink(f)
      falla_de_servicio(c, x$url, "unzip",
                        causa = "The server answered, but not with a zip containing a shapefile.")
    }
    archivo <- archivo[which.max(file.info(archivo)$mtime)]
    if(!enco == "UTF-8"){
      a <- descarga_o_falla(
        sf::st_read(archivo, crs = x$crs, options = glue::glue("ENCODING=", enco),
                    quiet = TRUE), c, x$url)
    } else {
      a <- descarga_o_falla(sf::st_read(archivo, crs = x$crs, quiet = TRUE), c, x$url)
    }
  } else if (length(capas_de_la_url(x$url)) > 1) {
    a <- leer_partes(x)
  } else {
    a <- leer_servicio(x$url, x$crs, enco, c)
  }
  a
}

# quiet = TRUE en todas las lecturas y descargas: st_read() y download.file()
# escriben en la consola por fuera de message() -lo comprobe: suppressMessages()
# no las calla-, y CRAN pide que la salida se pueda silenciar. Lo que
# el usuario necesita saber -que se baja una capa, que se reintenta, que se
# repararon geometrias- ya lo dicen los message() del paquete.
leer_servicio <- function(url, crs, enco, capa) {
  con_reintentos(function() {
    if (!enco == "UTF-8") {
      sf::st_read(url, crs = crs, options = glue::glue("ENCODING=", enco), quiet = TRUE)
    } else {
      sf::st_read(url, crs = crs, quiet = TRUE)
    }
  }, capa, url)
}

# El servidor del IGM devolvia 500 una de cada cinco veces, y el geocodificador
# de la IDE pasa ratos en 504 (#27): fallos de un momento, que el pedido
# siguiente ya no tiene. Por eso lo que se baja de la red se reintenta. Lo que
# esperar no arregla -una capa que no existe, un certificado roto- no, porque
# solo demoraria el aviso.
#
# intento es una funcion y no una expresion: volver a forzar una promesa que ya
# fallo la reevalua, pero con un aviso de R que terminaria en el mensaje de
# error. Cuando anda a la primera no hay ninguna espera ni costo agregado.
con_reintentos <- function(intento, capa, url, accion = "read") {
  n <- opcion_intentos()
  espera <- opcion_espera()
  for (i in seq_len(n)) {
    # Los avisos de un intento que falla son ruido -GDAL repite los suyos en
    # cada uno-, y la causa igual llega en el error. Los del intento que anda
    # son del usuario, y vuelven a salir. Se guardan en un entorno, por lo
    # mismo que en descarga_o_falla().
    avisos <- new.env(parent = emptyenv())
    avisos$lista <- list()
    r <- tryCatch(
      withCallingHandlers(
        list(valor = descarga_o_falla(intento(), capa, url, accion, intentos = i)),
        warning = function(w) {
          avisos$lista[[length(avisos$lista) + 1]] <- w
          invokeRestart("muffleWarning")
        }),
      error = function(e) e)
    if (!inherits(r, "error")) {
      for (w in avisos$lista) warning(w)
      return(r$valor)
    }
    if (i == n || es_permanente(conditionMessage(r))) stop(r)
    segundos <- min(espera * 2^(i - 1), max(espera, 30))
    message(glue::glue("Attempt {i} of {n} to {accion} the layer '{capa}' failed; ",
                       "retrying in {segundos} seconds."))
    esperar(segundos)
  }
}

# Lo que se reconoce como permanente, por el texto que dejan GDAL y
# download.file(). Lo que no se reconoce se reintenta: si un texto cambia entre
# versiones o idiomas, lo peor que pasa son intentos de mas, no perder el
# reintento de un fallo de un momento. 408 y 429 no estan: son transitorios.
# "cannot open destfile" es la carpeta local, por si la guarda de load_geouy()
# no lo detecto.
es_permanente <- function(mensaje) {
  grepl(paste0("HTTP error code : (400|401|403|404|405|410)\\b|",
               "HTTP status was '(400|401|403|404|405|410)\\b|",
               "SSL certificate problem|SSL peer certificate|",
               "cannot open destfile"), mensaje)
}

opcion_intentos <- function() {
  n <- getOption("geouy.attempts", intentos_por_omision())
  if (!is.numeric(n) || length(n) != 1 || !is.finite(n) || n < 1 || n > 100 ||
      n != round(n)) {
    stop("The option geouy.attempts must be a whole number from 1 to 100.", call. = FALSE)
  }
  as.integer(n)
}

opcion_espera <- function() {
  s <- getOption("geouy.retry_wait", 5)
  if (!is.numeric(s) || length(s) != 1 || !is.finite(s) || s < 0) {
    stop("The option geouy.retry_wait must be a number of seconds, 0 or more.",
         call. = FALSE)
  }
  s
}

# R corta toda descarga a los getOption("timeout") segundos, 60 por omision, y
# es el tiempo total, no el de inactividad: las capas de cobertura del suelo de
# Ambiente pesan 130 MB y una tesela de las ortofotos llega a 1,3 GB, asi que con
# una conexion comun la descarga se cortaba a mitad de camino. Mientras se baja,
# el tope pasa a una hora, salvo que el usuario haya puesto uno mayor, y despues
# vuelve a lo que estaba.
bajar_archivo <- function(url, destino) {
  viejo <- options(timeout = max(getOption("timeout"), 3600))
  on.exit(options(viejo), add = TRUE)
  download.file(url, destino, mode = "wb", method = "libcurl", quiet = TRUE)
}

# Durante R CMD check, un solo intento: si un servidor esta caido, los ejemplos
# no tienen por que tardar el triple en avisarlo. R CMD check define esta
# variable antes de correr los ejemplos, y el proceso que los corre la hereda.
intentos_por_omision <- function() {
  if (nzchar(Sys.getenv("_R_CHECK_PACKAGE_NAME_"))) 1L else 3L
}

# Aparte, para que los tests puedan reemplazarlas: una para no esperar, la otra
# para simular un rename que falla.
esperar <- function(segundos) Sys.sleep(segundos)
renombrar <- function(de, a) file.rename(de, a)

# Una capa del paquete puede juntar varias del mismo servicio: "Calles" pide en
# su URL los ejes de UTE, que cubren el interior, y los de la Intendencia, que
# cubren Montevideo. sf::st_read() con esa URL lee solo la primera, y avisa, asi
# que "Calles" venia sin Montevideo (#75). Cada parte se lee con su propia URL,
# con un solo typeName, y no con el argumento layer de st_read(), que depende de
# la version de GDAL.
capas_de_la_url <- function(url) {
  if (!grepl("[?&]typeNames?=", url, ignore.case = TRUE)) return(character())
  tn <- sub(".*[?&]typeNames?=([^&#]*).*", "\\1", url, ignore.case = TRUE)
  strsplit(utils::URLdecode(tn), ",", fixed = TRUE)[[1]]
}

con_una_capa <- function(url, parte) {
  sub("([?&]typeNames?=)[^&#]*", paste0("\\1", utils::URLencode(parte)), url,
      ignore.case = TRUE)
}

# Cada parte tiene su propia fila en el metadata, con la misma URL y un solo
# typeName: de ahi salen su CRS, su codificacion y cuales son su codigo y su
# nombre. Un test comprueba que esas filas existan.
leer_partes <- function(x) {
  md <- geouy::metadata
  piezas <- lapply(capas_de_la_url(x$url), function(parte) {
    url <- con_una_capa(x$url, parte)
    fila <- md[md$url %in% url, ]
    if (nrow(fila) != 1) {
      stop(glue::glue("The metadata has no layer for '{parte}', part of '{x$capa}'."))
    }
    list(datos = leer_servicio(url, fila$crs, fila$enc, fila$capa), fila = fila)
  })
  unir_capas(piezas, x)
}

# Junta las partes conservando todas sus columnas, con NA donde una parte no
# tiene la de la otra: asi juntas son lo mismo que por separado. Ademas, el
# codigo y el nombre de cada parte se copian a las columnas que declara la capa
# unida, como texto -en una el codigo es texto y en la otra es entero-, para que
# where_uy() busque en todas las filas; y la columna capa dice de cual de las
# partes sale cada fila.
unir_capas <- function(piezas, x) {
  partes <- lapply(piezas, function(p) {
    a <- p$datos
    f <- p$fila
    # Si el metadata declara una columna que la capa no trae, que el error lo
    # diga, y no uno sobre longitudes al copiarla.
    for (columna in stats::na.omit(c(f$cod, f$name))) {
      if (!columna %in% names(a)) {
        stop(glue::glue("The metadata declares {columna} as a column of '{f$capa}', ",
                        "but the layer does not bring it."))
      }
    }
    # Si una parte ya trajera una columna capa, se conserva con otro nombre.
    if ("capa" %in% names(a)) names(a)[names(a) == "capa"] <- "capa_original"
    # rep() y no un valor suelto: una parte puede venir sin filas.
    vacio <- rep(NA_character_, nrow(a))
    a[[x$cod]] <- if (is.na(f$cod)) vacio else as.character(a[[f$cod]])
    a[[x$name]] <- if (is.na(f$name)) vacio else as.character(a[[f$name]])
    a$capa <- rep(f$capa, nrow(a))
    # rbind() exige el mismo CRS en todas.
    if (sf::st_crs(a) != sf::st_crs(x$crs)) a <- sf::st_transform(a, x$crs)
    a
  })
  geom <- attr(partes[[1]], "sf_column")
  partes <- lapply(partes, function(a) {
    if (!identical(attr(a, "sf_column"), geom)) sf::st_geometry(a) <- geom
    a
  })
  columnas <- unique(unlist(lapply(partes, names)))
  # Una columna que esta en varias partes con tipos distintos -una fecha en una
  # y texto en otra- no se puede apilar: pasa a texto en todas.
  for (n in setdiff(columnas, geom)) {
    clases <- unique(lapply(partes, function(a) if (n %in% names(a)) class(a[[n]])))
    clases <- Filter(Negate(is.null), clases)
    if (length(clases) > 1) {
      partes <- lapply(partes, function(a) {
        if (n %in% names(a)) a[[n]] <- as.character(a[[n]])
        a
      })
    }
  }
  partes <- lapply(partes, function(a) {
    for (n in setdiff(columnas, names(a))) a[[n]] <- rep(NA, nrow(a))
    a[, columnas]
  })
  do.call(rbind, partes)
}

# Un dato oficial no es necesariamente un dato valido, y sf usa dos motores que no
# coinciden en que es valido:
#
#  - GEOS, geometria plana, que es lo que se usa en un CRS proyectado. Marca los
#    anillos que se cruzan a si mismos: dos en "Departamentos" y en "Deptos", en
#    la misma coordenada.
#  - s2, geometria esferica, que sf usa por omision con coordenadas geograficas.
#    Ademas rechaza los vertices consecutivos repetidos, que GEOS acepta. Medido:
#    GEOS no ve ningun problema en "Secciones" ni en "Segmentos", y s2 rechaza 10
#    y 20 geometrias respectivamente.
#
# Las operaciones que calcula s2 contra una de esas geometrias -un st_join(), un
# st_centroid()- cortan con error, que es lo que rompia which_uy() (#34). Asi que "invalida" es invalida para cualquiera
# de los dos, y se chequean los dos siempre, sin importar como tenga configurado
# sf el usuario en ese momento: sf_use_s2() es estado global y lo puede cambiar
# despues de cargar la capa.
#
# Se reparan solo esas, no la capa entera: el resto conserva exactamente las
# coordenadas que publico el organismo. La unica excepcion es de tipo, no de
# coordenadas: si la capa es de POLYGON y una reparacion parte una geometria en
# dos, la capa entera pasa a MULTIPOLYGON para no quedar mezclada. Lo que mas
# cuesta es validar: menos de un segundo en la mayoria de las capas, y unos cinco
# en "Zonas", que tiene 78.035 geometrias.
#
# Y si sanear falla, la capa se devuelve como estaba, con un warning que lo dice:
# todo va envuelto, para que sanear no sea la razon de que una capa deje de
# cargar.
sanear <- function(a, capa) {
  if (!nrow(a)) return(a)
  tryCatch(reparar_invalidas(a, capa), error = function(e) {
    warning(glue::glue("The geometries of '{capa}' could not be checked or repaired ",
                       "({conditionMessage(e)}); the layer is returned as is."),
            call. = FALSE)
    a
  })
}

reparar_invalidas <- function(a, capa) {
  geom <- sf::st_geometry(a)
  # GEOS y s2 solo entienden geometrias lineales. Las curvas -MULTISURFACE,
  # MULTICURVE, que publica el MTOP en "Balnearios", "Lagunas publicas" y "Cursos
  # de agua navegables y flotables", y RENARE en "CONEAT"- ni siquiera se pueden
  # evaluar: st_is_valid() da NA y st_make_valid() falla. No son invalidas, son de
  # un tipo que estos motores no manejan, asi que quedan como estan y sin avisar.
  # Sin esto, cada carga de esas capas decia que ninguna de sus geometrias se
  # podia reparar, y en "CONEAT", con 237.681, intentarlo sumaba casi tres minutos.
  # Las colecciones -GEOMETRYCOLLECTION- tampoco se tocan: pueden traer curvas
  # adentro, y al repararlas se perderian las partes de otra dimension, como un
  # punto junto a un poligono. No las publica ninguna de las capas que se pueden
  # descargar.
  evaluables <- which(sf::st_is(geom, c("POINT", "MULTIPOINT", "LINESTRING",
                                        "MULTILINESTRING", "POLYGON",
                                        "MULTIPOLYGON")))
  if (!length(evaluables)) return(a)
  malas <- evaluables[invalidas(a[evaluables, ])]
  if (!length(malas)) return(a)

  tipo <- as.character(sf::st_geometry_type(a, by_geometry = FALSE))
  familia <- sub("^MULTI", "", tipo)
  dimension <- unname(c(POINT = 0L, LINESTRING = 1L, POLYGON = 2L)[familia])
  crs <- sf::st_crs(geom)

  # Primer paso: la reparacion comun, que no mueve nada que no haga falta.
  arreglos <- reparar(geom[malas], familia, dimension)
  bien <- validadas(arreglos, crs)

  # Segundo paso, solo para las que siguen invalidas: con precision de
  # milimetro. Hay vertices a un nanometro de otro vertice -en "Deptos", Maldonado
  # y Rocha, a 1e-9 m- o de una arista que no es la suya, que es ruido de punto
  # flotante y no dato: GEOS los da por distintos, y en coordenadas geograficas
  # s2 los ve como un vertice repetido o como dos aristas que se cruzan, y
  # rechaza la geometria. Con la grilla de milimetro pasan a coincidir y
  # st_make_valid() lo resuelve. Va como segundo paso y no para todas porque la
  # grilla tambien puede llevarse detalles mas chicos que un milimetro, y eso
  # solo se justifica donde hace falta.
  con_grilla <- rep(FALSE, length(malas))
  precision <- precision_milimetro(crs)
  if (any(!bien) && !is.na(precision)) {
    resto <- which(!bien)
    segundos <- reparar(geom[malas[resto]], familia, dimension, precision)
    ok <- validadas(segundos, crs)
    arreglos[resto[ok]] <- segundos[ok]
    bien[resto[ok]] <- TRUE
    con_grilla[resto[ok]] <- TRUE
  }

  if (any(bien)) {
    nuevas <- sf::st_sfc(arreglos[bien], crs = sf::st_crs(geom))
    if (!is.na(dimension)) {
      multi <- paste0("MULTI", familia)
      if (tipo == familia && all(lengths(nuevas) == 1)) {
        # La capa es de geometrias simples y ninguna reparacion la partio.
        nuevas <- sf::st_cast(nuevas, familia)
      } else if (tipo == familia) {
        # Alguna reparacion partio una geometria en dos: la capa pasa entera a
        # MULTI, que no pierde nada, en vez de quedar mezclada.
        geom <- sf::st_cast(geom, multi)
      }
    }
    geom[malas[bien]] <- nuevas
    sf::st_geometry(a) <- geom
    grilla <- if (any(con_grilla)) {
      glue::glue(" ({sum(con_grilla)} of them at millimetre precision, which can ",
                 "drop detail smaller than that)")
    } else ""
    message(glue::glue("{sum(bien)} of {length(geom)} geometries of '{capa}' ",
                       "were invalid as published and were repaired with ",
                       "sf::st_make_valid(){grilla}. Use make_valid = FALSE to get ",
                       "them as the server publishes them."))
  }
  # Las que no se pudieron reparar quedan como estaban, pero la capa sigue
  # teniendo geometrias invalidas y probablemente corte mas adelante: eso si
  # tiene que verse.
  if (any(!bien)) {
    warning(glue::glue("{sum(!bien)} of {length(geom)} geometries of '{capa}' ",
                       "are invalid as published and could not be repaired; ",
                       "they are left as is."), call. = FALSE)
  }
  a
}

# Repara las geometrias con GEOS, despues de sacarles los vertices repetidos, y
# devuelve una lista con una geometria por entrada, o NULL donde no se pudo.
# Nunca cambia la dimension de una fila: si la reparacion la deja sin
# nada de su dimension -un poligono sin area colapsa a una linea-, esa queda
# NULL y la geometria original se conserva.
#
# Todas juntas primero, porque es mucho mas rapido: con 2000 invalidas, una sola
# llamada a st_make_valid() tarda unas cien veces menos que una por fila. Solo pasan de
# a una las que vuelven como coleccion o de otra dimension, y todas de a una si
# la llamada conjunta falla.
reparar <- function(g, familia, dimension, precision = NA) {
  # En una capa de tipo GEOMETRY no hay una familia a la que volver: cada fila
  # tiene que conservar su propia dimension.
  esperada <- if (is.na(dimension)) sf::st_dimension(g) else rep(dimension, length(g))
  if (!is.na(precision)) g <- sf::st_set_precision(g, precision)
  # Si sacar los repetidos fallara, se repara igual, como antes de existir
  # este paso: que una geometria rara no deje sin reparar a todas las demas.
  g <- tryCatch(sin_repetidos(en_la_grilla(g)), error = function(e) g)
  juntas <- tryCatch(con_s2(FALSE, st_make_valid(g)), error = function(e) NULL)

  if (is.null(juntas)) {
    return(lapply(seq_along(g), function(i) {
      r <- tryCatch(con_s2(FALSE, st_make_valid(g[i])), error = function(e) NULL)
      if (is.null(r)) NULL else a_su_dimension(r, familia, esperada[i])
    }))
  }

  dim_r <- sf::st_dimension(juntas)
  directas <- !sf::st_is(juntas, "GEOMETRYCOLLECTION") & !sf::st_is_empty(juntas) &
    !is.na(dim_r) & !is.na(esperada) & dim_r == esperada
  salida <- vector("list", length(g))
  if (any(directas)) {
    listas <- if (is.na(dimension)) juntas[directas] else sf::st_cast(juntas[directas], paste0("MULTI", familia))
    salida[directas] <- unclass(listas)
  }
  for (i in which(!directas)) {
    salida[i] <- list(a_su_dimension(juntas[i], familia, esperada[i]))
  }
  salida
}

# Saca los vertices consecutivos repetidos de las lineas y los anillos, que s2
# rechaza y GEOS acepta. Con GEOS anterior a 3.10, sf repara con otro metodo
# que devuelve tal cual lo que GEOS da por valido, con el vertice repetido
# adentro; hacerlo aca no depende de la version. Una geometria a la que alguna
# linea o anillo le quedaria sin puntos suficientes queda como estaba, y la
# resuelve -o no- st_make_valid().
sin_repetidos <- function(g) {
  if (!length(g)) return(g)
  depurar <- function(m, minimo) {
    if (!nrow(m)) return(m)
    # Solo cuentan x e y: los dos motores validan en el plano o en la esfera, y
    # una Z distinta no salva a un vertice repetido.
    xy <- m[, 1:2, drop = FALSE]
    distinto <- xy[-1, , drop = FALSE] != xy[-nrow(xy), , drop = FALSE]
    queda <- c(TRUE, rowSums(distinto) > 0)
    queda[is.na(queda)] <- TRUE
    if (sum(queda) < minimo) NULL else m[queda, , drop = FALSE]
  }
  una <- function(x) {
    minimo <- switch(class(x)[2], LINESTRING = , MULTILINESTRING = 2L,
                     POLYGON = , MULTIPOLYGON = 4L, NA)
    if (is.na(minimo)) return(x)
    recorrer <- function(y) {
      if (is.matrix(y)) return(depurar(y, minimo))
      r <- lapply(y, recorrer)
      if (any(vapply(r, is.null, logical(1)))) NULL else r
    }
    r <- recorrer(unclass(x))
    if (is.null(r)) return(x)
    class(r) <- class(x)
    r
  }
  con_atributos(sf::st_sfc(lapply(g, una), crs = sf::st_crs(g)), g)
}

# Lleva los vertices a la grilla de la precision de g, si tiene: asi, los que
# quedan a un nanometro de otro pasan a ser repetidos y sin_repetidos() los
# saca. Va por WKB porque es el mismo redondeo que aplica sf al pasarle las
# geometrias a GEOS; el de R desempata distinto, y un vertice que cae justo en
# la mitad terminaria en otro lugar que el que ve GEOS.
en_la_grilla <- function(g) {
  if (!length(g) || sf::st_precision(g) == 0) return(g)
  con_atributos(sf::st_as_sfc(sf::st_as_binary(g), crs = sf::st_crs(g)), g)
}

# Devuelve r con la precision y la orientacion de g, que reconstruir el sfc
# pierde.
con_atributos <- function(r, g) {
  r <- sf::st_set_precision(r, sf::st_precision(g))
  attr(r, "oriented") <- attr(g, "oriented")
  r
}

# Deja una geometria ya reparada en la dimension que tenia, o NULL si no queda
# nada de esa dimension.
a_su_dimension <- function(r, familia, esperada) {
  if (is.na(esperada) || all(sf::st_is_empty(r))) return(NULL)
  if (any(sf::st_is(r, "GEOMETRYCOLLECTION"))) {
    objetivo <- c("POINT", "LINESTRING", "POLYGON")[esperada + 1L]
    r <- suppressWarnings(sf::st_collection_extract(r, objetivo))
  }
  r <- r[!sf::st_is_empty(r) & sf::st_dimension(r) %in% esperada]
  if (!length(r)) return(NULL)
  unida <- sf::st_combine(r)
  if (familia %in% c("POINT", "LINESTRING", "POLYGON")) {
    unida <- sf::st_cast(unida, paste0("MULTI", familia))
  }
  unida[[1]]
}

# Cuales de las geometrias reparadas son validas para los dos motores. La
# reparacion es con GEOS, y hay geometrias que s2 rechaza y GEOS no sabe arreglar
# -un poligono de aristas largas que se cruzan sobre la esfera-: esas no pueden
# figurar como reparadas, porque el mensaje estaria diciendo algo falso.
validadas <- function(arreglos, crs) {
  bien <- !vapply(arreglos, is.null, logical(1))
  if (any(bien)) {
    candidatas <- sf::st_sf(geometry = sf::st_sfc(arreglos[bien], crs = crs))
    siguen <- invalidas(candidatas)
    if (length(siguen)) bien[which(bien)[siguen]] <- FALSE
  }
  bien
}

# La precision que equivale a un milimetro en las unidades del CRS, o NA si las
# unidades no se conocen. Sin esta cuenta, la misma cifra que es un milimetro en
# metros seria un metro en un CRS en kilometros, o cien en uno sin CRS con
# coordenadas en grados.
precision_milimetro <- function(crs) {
  if (is.na(crs)) return(NA_real_)
  unidades <- crs$units_gdal
  if (identical(unidades, "degree")) return(1e8)  # 1e-8 grados, alrededor de 1 mm
  if (identical(unidades, "metre")) return(1000)
  NA_real_
}

# Las filas invalidas para GEOS o para s2. Si el chequeo esferico no se puede
# hacer -una capa sin CRS, o uno que no se puede llevar a 4326-, queda el plano.
invalidas <- function(a) {
  plana <- con_s2(FALSE, sf::st_is_valid(a))
  esferica <- tryCatch(
    con_s2(TRUE, sf::st_is_valid(
      if (isTRUE(sf::st_is_longlat(a))) a else sf::st_transform(a, 4326))),
    error = function(e) rep(TRUE, nrow(a)))
  # NA es una geometria que ni siquiera se puede evaluar: tambien va a reparar.
  which(is.na(plana) | !plana | is.na(esferica) | !esferica)
}

# Evalua expr con s2 prendido o apagado, y deja sf_use_s2() como estaba.
con_s2 <- function(usar, expr) {
  anterior <- suppressMessages(sf::sf_use_s2(usar))
  on.exit(suppressMessages(sf::sf_use_s2(anterior)), add = TRUE)
  expr
}
