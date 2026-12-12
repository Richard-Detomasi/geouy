#' Geocode Addresses with the IDE Service
#'
#' Turns addresses into coordinates with the address service of the Spatial
#' Data Infrastructure of Uruguay (IDE).
#'
#' @family service
#' @param x Dataframe with unless 3 variables: dpto = corresponding to the department, loc = city / location, dir = to the address.
#' @param details Logical. With \code{FALSE}, the default, only the \code{x} and
#'   \code{y} coordinates are added; with \code{TRUE}, also \code{idTipoClasificacion}
#'   and \code{error}.
#' @keywords geocoding IDE_uy
#' @importFrom  rjson fromJSON
#' @return The data frame \code{x} with the coordinates appended (\code{x} and
#'   \code{y}). Rows whose address is empty are dropped before querying the service.
#' @export
#' @details The address service is documented at
#'   \url{https://direcciones.ide.uy/swagger-ui.html#/geocode,_reverse,_inversa}.
#' @examples
#'\donttest{
#' x <- data.frame(dpto = "Montevideo", loc = "Montevideo",
#'                 dir = "Av. 18 de julio 1453")
#' puntos <- try(geocode_ide_uy(x), silent = TRUE)
#' if (inherits(puntos, "try-error")) message(puntos) else puntos
#'}

geocode_ide_uy <- function(x, details = FALSE) {
  stopifnot(is.data.frame(x))
  stopifnot(is.character(x$dpto), "dpto" %in% colnames(x), length(x$dpto) >= 1)
  stopifnot(is.character(x$loc), "loc" %in% colnames(x))
  stopifnot(is.character(x$dir), "dir" %in% colnames(x))
  if (!has_internet()) stop("No internet access detected. Please check your connection.")
  x <- x %>% dplyr::mutate(dir = stringr::str_trim(dir)) %>% dplyr::filter(nchar(dir) > 0)
  # seq_len() y no 1:nrow(x): si todas las direcciones venian vacias, el filtro
  # de arriba deja cero filas y 1:0 recorre 1 y 0, que termina en "subindice
  # fuera de los limites".
  for (i in seq_len(nrow(x))) {
    p <- glue::glue("https://direcciones.ide.uy/api/v0/geocode/BusquedaDireccion?calle={x[i,'dir']}&departamento={x[i,'dpto']}&localidad={x[i,'loc']}.json") %>% 
      stringr::str_replace_all(" ", "%20") 
    p <- consultar_direcciones(p, glue::glue("the address '{x[i, 'dir']}, {x[i, 'loc']}, {x[i, 'dpto']}'"))
    x[i, "x"] <- p$puntoX
    x[i, "y"] <- p$puntoY
    if (details == TRUE) {
      x[i, "idTipoClasificacion"] <- p$idTipoClasificacion
      x[i, "error"] <- p$error
    }
    
    p <- NULL 
    # La espera es para espaciar los pedidos al servicio, asi que despues del
    # ultimo no hace falta: con una sola direccion la funcion esperaba diez
    # segundos antes de devolver, sin ningun pedido siguiente que espaciar.
    if (i < nrow(x)) Sys.sleep(10)
  }
  return(x)
}

# Lo que se pide al servicio de direcciones de la IDE pasa por aca. Con
# readLines() a secas, si el servicio no respondia el error era "cannot open
# the connection to '<url>'": no decia que servicio ni que se estaba buscando,
# y la causa -"Could not resolve host", "status was '503 ...'"- quedaba en un
# warning aparte. Y si contestaba una lista vacia, que es lo que hace con un
# departamento que no existe, el [[1]] cortaba con "subscript out of bounds".
# Ahora los dos casos dan un error que dice que servicio, que se pregunto y que
# paso, como los de load_geouy(). Devuelve el primer resultado.
servicio_direcciones <- "https://direcciones.ide.uy"

consultar_direcciones <- function(url, que) {
  # Los avisos se juntan en un entorno de esta llamada, como en
  # descarga_o_falla(), y se callan: si el pedido falla van al detalle, y si
  # anda no dicen nada que importe (antes tambien se callaban).
  avisos <- new.env(parent = emptyenv())
  avisos$textos <- character()
  texto <- tryCatch(
    withCallingHandlers(leer_url(url),
                        warning = function(w) {
                          avisos$textos <- c(avisos$textos, conditionMessage(w))
                          invokeRestart("muffleWarning")
                        }),
    error = function(e) e)
  if (inherits(texto, "error")) {
    detalle <- paste(unique(c(conditionMessage(texto), avisos$textos)), collapse = "\n")
    stop(glue::glue("Could not query the address service of the IDE ",
                    "({servicio_direcciones}) for {que}. The server may be down ",
                    "or the service may have changed.\nDetails: {detalle}"), call. = FALSE)
  }
  datos <- tryCatch(suppressWarnings(rjson::fromJSON(paste(texto, collapse = ""))),
                    error = function(e) NULL)
  if (!is.list(datos)) {
    stop(glue::glue("The address service of the IDE ({servicio_direcciones}) ",
                    "answered for {que}, but not with a list of results. The ",
                    "service may have changed."), call. = FALSE)
  }
  # Que no encuentre nada se informa con un error, como antes, y no con NA:
  # cambiar eso cambiaria lo que devuelve la funcion.
  if (length(datos) == 0) {
    stop(glue::glue("The address service of the IDE ({servicio_direcciones}) ",
                    "found nothing for {que}."), call. = FALSE)
  }
  datos[[1]]
}

# Aparte, para que los tests puedan reemplazarla y probar los fallos sin red.
leer_url <- function(url) readLines(url, warn = FALSE)
