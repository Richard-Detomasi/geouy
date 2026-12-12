#' Reverse Geocode Coordinates with the IDE Service
#'
#' Turns coordinates in EPSG:4326 (latitude and longitude) into addresses with
#' the address service of the Spatial Data Infrastructure of Uruguay (IDE).
#'
#' @family service
#' @param x Dataframe with unless 2 variables: lat = latitud in EPSG:4326 & longitud in EPSG:4326.
#' @param details Logical. With \code{FALSE}, the default, the address fields listed
#'   under Value are added; with \code{TRUE}, the identifiers and status fields the
#'   service returns are added as well.
#' @keywords reverse geocoding IDE_uy
#' @importFrom  rjson fromJSON
#' @return The data frame \code{x}, without the rows whose coordinates are missing,
#'   with the address variables appended (address, nomVia, tip_via, portalNumber, letra, 
#' postalCode, localidad, departamento, manzana, solar and km)
#' @export
#' @details The address service is documented at
#'   \url{https://direcciones.ide.uy/swagger-ui.html#/Geocode}.
#' @examples
#'\donttest{
#' x <- data.frame(lat = -34.77882, lon = -56.06476)
#' direccion <- try(reverse_ide_uy(x), silent = TRUE)
#' if (inherits(direccion, "try-error")) message(direccion) else direccion
#'}

reverse_ide_uy <- function(x, details = FALSE) {
  stopifnot(is.data.frame(x))
  stopifnot(is.numeric(x$lat), "lat" %in% colnames(x), length(x$lat) >= 1)
  stopifnot(is.numeric(x$lon), "lon" %in% colnames(x))
  if (!has_internet()) stop("No internet access detected. Please check your connection.")
  # Las coordenadas ya son numeros: alcanza con sacar las filas sin ellas, NA o
  # NaN, antes de consultar el servicio, que con un NaN responde 500.
  x <- x %>% dplyr::filter(!is.na(lat) & !is.na(lon))
  # seq_len() y no 1:nrow(x), por lo mismo que en geocode_ide_uy(): con cero
  # filas, 1:0 recorre 1 y 0.
  for (i in seq_len(nrow(x))) {
    p <- glue::glue("https://direcciones.ide.uy/api/v1/geocode/reverse?latitud={x[i,'lat']}&limit=1&longitud={x[i,'lon']}") %>% 
      stringr::str_replace_all(" ", "%20") 
    p <- consultar_direcciones(p, glue::glue("the coordinates lat {x[i, 'lat']}, lon {x[i, 'lon']}"))
    x[i, "address"] <- ifelse(is.null(p$address), NA, p$address)
    x[i, "nomVia"] <- ifelse(is.null(p$nomVia), NA, p$nomVia)  
    x[i, "tip_via"] <- ifelse(is.null(p$tip_via), NA, p$tip_via)       
    x[i,"portalNumber"] <- ifelse(is.null(p$portalNumber), NA, p$portalNumber)  
    x[i,"letra"] <- ifelse(is.null(p$letra), NA, p$letra)        
    x[i,"postalCode"] <- ifelse(is.null(p$postalCode), NA, p$postalCode)       
    x[i,"localidad"] <- ifelse(is.null(p$localidad), NA, p$localidad)       
    x[i,"departamento"] <- ifelse(is.null(p$departamento), NA, p$departamento)  
    x[i,"manzana"] <- ifelse(is.null(p$manzana), NA, p$manzana)        
    x[i,"solar"] <- ifelse(is.null(p$solar), NA, p$solar)              
    x[i,"km"] <- ifelse(is.null(p$km), NA,p$km)             
                         
    if (details == TRUE) {
      x[i, "type"] <- ifelse(is.null(p$type), NA, p$type)
      x[i, "id_ide"] <- ifelse(is.null(p$id), NA, p$id)
      x[i, "idCalle"] <- ifelse(is.null(p$idCalle), NA, p$idCalle) 
      x[i, "idLocalidad"] <- ifelse(is.null(p$idLocalidad), NA, p$idLocalidad)
      x[i, "idDepartamento"] <- ifelse(is.null(p$idDepartamento), NA, p$idDepartamento)
      x[i, "inmueble"] <- ifelse(is.null(p$inmueble), NA, p$inmueble)       
      x[i, "idCalleEsq"] <- ifelse(is.null(p$idCalleEsq), NA, p$idCalleEsq)
      x[i, "state"] <- ifelse(is.null(p$state), NA, p$state)      
      x[i, "stateMsg"] <- ifelse(is.null(p$stateMsg), NA, p$stateMsg)
      x[i, "source"] <- ifelse(is.null(p$source), NA, p$source)   
    }
    p <- NULL
    # Espacia los pedidos en tandas grandes; despues del ultimo no hace falta.
    if (nrow(x) > 10 && i < nrow(x)){
      Sys.sleep(10)
    }
  }
  return(x)
}
