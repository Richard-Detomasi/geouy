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
    p <- suppressWarnings(rjson::fromJSON(paste(readLines(p), collapse=""))[[1]])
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
