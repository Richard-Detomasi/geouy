#' Check Whether an sf Object Matches Uruguay in EPSG:4326
#'
#' Tests whether an \code{sf} object is in EPSG:4326 and, if it is, which
#' percentage of its geometries fall in Uruguay.
#'
#' @family crs
#' @param x An 'sf' object with the same crs as the homonym parameter
#' @keywords CRS sf Uruguay
#' @return A character string. If \code{x} is not in the CRS being tested it says so;
#'   otherwise it gives the percentage of its geometries that fall in Uruguay.
#' @export
#' @examples
#'\donttest{
#' # Two downloads from different services: the one for x, and "Uruguay", which
#' # is.uy4326() fetches internally to compare against. The try() has to cover
#' # both, since one of them failing is enough to break the example.
#' resultado <- try({
#'   x <- load_geouy("Peajes")
#'   is.uy4326(x)
#' }, silent = TRUE)
#' if (inherits(resultado, "try-error")) message(resultado) else resultado
#'}

is.uy4326 <- function(x){
  if (!methods::is(x, "sf")) stop("The object you want to process is not class sf")
  y <- geouy::load_geouy("Uruguay", crs = 4326)
  if (sf::st_crs(x) != sf::st_crs(y)) {
    return("The object you want to process is not at CRS 4326")
  } else {
  y$geometry <- NULL
  x1 <- sf::st_join(x, y, left = FALSE)
  x2 <- (nrow(x1) / nrow(x)) * 100
  return(ifelse(x2 == 0, "Your object has no geometry in Uruguay... Try 5381, 5382 or 32721",
                glue::glue("Your object has {x2}% of matches with Uruguay CRS 4326")))
  }
}

#' Check Whether an sf Object Matches Uruguay in EPSG:32721
#'
#' Tests whether an \code{sf} object is in EPSG:32721 and, if it is, which
#' percentage of its geometries fall in Uruguay.
#'
#' @family crs
#' @param x An 'sf' object with the same crs as the homonym parameter
#' @keywords CRS sf Uruguay
#' @return A character string. If \code{x} is not in the CRS being tested it says so;
#'   otherwise it gives the percentage of its geometries that fall in Uruguay.
#' @export
#' @examples
#'\donttest{
#' # Two downloads from different services: the one for x, and "Uruguay", which
#' # is.uy32721() fetches internally to compare against. The try() has to cover
#' # both, since one of them failing is enough to break the example.
#' resultado <- try({
#'   x <- load_geouy("Peajes")
#'   is.uy32721(x)
#' }, silent = TRUE)
#' if (inherits(resultado, "try-error")) message(resultado) else resultado
#'}

is.uy32721 <- function(x){
  if (!methods::is(x, "sf")) stop("The object you want to process is not class sf")
  y <- geouy::load_geouy("Uruguay", crs = 32721)
  if (sf::st_crs(x) != sf::st_crs(y)){
    return("The object you want to process is not at CRS 32721")
  } else {
    y$geometry <- NULL
    x1 <- sf::st_join(x, y, left = FALSE)
    x2 <- (nrow(x1) / nrow(x)) * 100
    return(ifelse(x2 == 0, "Your object has no geometry in Uruguay... Try 4326, 5381 or 5382",
                  glue::glue("Your object has {x2}% of matches with Uruguay CRS 32721")))
  }
}

#' Check Whether an sf Object Matches Uruguay in EPSG:5381
#'
#' Tests whether an \code{sf} object is in EPSG:5381 and, if it is, which
#' percentage of its geometries fall in Uruguay.
#'
#' @family crs
#' @param x An 'sf' object with the same crs as the homonym parameter
#' @keywords CRS sf Uruguay
#' @return A character string. If \code{x} is not in the CRS being tested it says so;
#'   otherwise it gives the percentage of its geometries that fall in Uruguay.
#' @export
#' @examples
#'\donttest{
#' # Two downloads from different services: the one for x, and "Uruguay", which
#' # is.uy5381() fetches internally to compare against. The try() has to cover
#' # both, since one of them failing is enough to break the example.
#' resultado <- try({
#'   x <- load_geouy("Peajes")
#'   is.uy5381(x)
#' }, silent = TRUE)
#' if (inherits(resultado, "try-error")) message(resultado) else resultado
#'}

is.uy5381 <- function(x){
  if (!methods::is(x, "sf")) stop("The object you want to process is not class sf")
  y <- geouy::load_geouy("Uruguay", crs = 5381)
  if (sf::st_crs(x) != sf::st_crs(y)) {
    return("The object you want to process is not at CRS 5381")
  } else {
  y$geometry <- NULL
  x1 <- sf::st_join(x, y, left = FALSE)
  x2 <- (nrow(x1) / nrow(x)) * 100
  return(ifelse(x2 == 0, "Your object has no geometry in Uruguay... Try 4326, 5382 or 32721",
                glue::glue("Your object has {x2}% of matches with Uruguay CRS 5381")))
  }
}

#' Check Whether an sf Object Matches Uruguay in EPSG:5382
#'
#' Tests whether an \code{sf} object is in EPSG:5382 and, if it is, which
#' percentage of its geometries fall in Uruguay.
#'
#' @param x An 'sf' object with the same crs as the homonym parameter
#' @family crs
#' @keywords CRS sf Uruguay
#' @return A character string. If \code{x} is not in the CRS being tested it says so;
#'   otherwise it gives the percentage of its geometries that fall in Uruguay.
#' @export
#' @examples
#'\donttest{
#' # Two downloads from different services: the one for x, and "Uruguay", which
#' # is.uy5382() fetches internally to compare against. The try() has to cover
#' # both, since one of them failing is enough to break the example.
#' resultado <- try({
#'   x <- load_geouy("Peajes")
#'   is.uy5382(x)
#' }, silent = TRUE)
#' if (inherits(resultado, "try-error")) message(resultado) else resultado
#'}

is.uy5382 <- function(x){
  if (!methods::is(x, "sf")) stop("The object you want to process is not class sf")
  y <- geouy::load_geouy("Uruguay", crs = 5382)
  if (sf::st_crs(x) != sf::st_crs(y)) {
    return("The object you want to process is not at CRS 5382")
  } else {
  y$geometry <- NULL
  x1 <- sf::st_join(x, y, left = FALSE)
  x2 <- (nrow(x1) / nrow(x)) * 100
  return(ifelse(x2 == 0, "Your object has no geometry in Uruguay... Try 4326, 5381 or 32721",
                glue::glue("Your object has {x2}% of matches with Uruguay CRS 5382")))
  }
}

#' Pipe operator
#'
#' See \code{magrittr::\link[magrittr]{\%>\%}} for details.
#'
#' @param lhs A value or the magrittr placeholder.
#' @param rhs A function call using the magrittr semantics.
#' @return The result of calling \code{rhs(lhs)}.
#' @name %>%
#' @rdname pipe
#' @keywords internal
#' @export
#' @importFrom magrittr %>%
#' @usage lhs \%>\% rhs
NULL