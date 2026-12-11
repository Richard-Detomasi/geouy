context("Testing geocode")

test_that("connection to IDE server working to geocoding", {
  skip_if_offline()
  skip_on_cran() # "IDEuy response time takes too long for testing times"
  
  x <- data.frame(cbind(dpto = "Montevideo", loc = "Montevideo", dir = "Av. 18 de julio 1453"), stringsAsFactors = FALSE)
  x1 <- geocode_ide_uy(x)
  testthat::expect_is(x1, "data.frame")
  testthat::expect_equal(ncol(x1), 5)
  x2 <- geocode_ide_uy(x, details = TRUE)
  testthat::expect_is(x2, "data.frame")
  testthat::expect_equal(ncol(x2), 7)
  # testthat::expect_equal(x1[4], structure(list(x = -56.184901), .Names = "x", row.names = c(NA, -1L), class = "data.frame"))
  # testthat::expect_equal(x1[4], structure(list(x = NA_real_), row.names = c(NA, -1L), class = "data.frame"))
  # testthat::expect_equal(x1[5], structure(list(y = -34.905193), .Names = "y", row.names = c(NA, -1L), class = "data.frame"))
  # testthat::expect_equal(x1[5], structure(list(x = NA_real_), row.names = c(NA, -1L), class = "data.frame"))
})

test_that("connection to IDE server working to reverse geocoding", {
  skip_if_offline()
  skip_on_cran() # "IDEuy response time takes too long for testing times"
  
  x <- data.frame(cbind(lat = -34.77882, lon = -56.06476))
  x1 <- reverse_ide_uy(x)
  
  testthat::expect_is(x1, "data.frame")
  testthat::expect_equal(ncol(x1), 13)
  # Las coordenadas vuelven como entraron, numeros y no texto (#70).
  testthat::expect_type(x1$lat, "double")
  testthat::expect_equal(x1[c("lat", "lon")], x)
  x2 <- reverse_ide_uy(x, details = TRUE)
  testthat::expect_is(x2, "data.frame")
  testthat::expect_equal(ncol(x2), 23)
 })

test_that("reverse_ide_uy() descarta las filas sin coordenadas y deja lat y lon como numeros", {
  # Sin red: con una coordenada faltante en cada fila no queda nada que
  # consultar, asi que alcanza con que has_internet() diga que hay conexion.
  # Un NaN tambien es una coordenada faltante: antes se mandaba al servicio,
  # que responde 500, y hacia fallar toda la llamada.
  local_mocked_bindings(has_internet = function() TRUE)
  x <- data.frame(lat = c(-34.77882, NA, NaN), lon = c(NA, -56.06476, -56.06476))
  r <- reverse_ide_uy(x)
  expect_equal(nrow(r), 0)
  expect_type(r$lat, "double")
  expect_type(r$lon, "double")
})

# Los fallos del servicio de direcciones, sin red: leer_url() es la que hace el
# pedido, y se reemplaza por una que falla como falla readLines() cuando el
# servidor no responde, o que devuelve lo que el servicio podria contestar.
una_direccion <- data.frame(dpto = "Montevideo", loc = "Montevideo",
                            dir = "Av. 18 de julio 1453")
unas_coordenadas <- data.frame(lat = -34.77882, lon = -56.06476)

test_that("si el servicio no responde, el error dice cual es, que se pedia y por que fallo", {
  local_mocked_bindings(
    has_internet = function() TRUE,
    leer_url = function(url) {
      warning("URL '", url, "': status was 'Could not resolve host: direcciones.ide.uy'")
      stop("cannot open the connection to '", url, "'")
    })
  m <- tryCatch(geocode_ide_uy(una_direccion), error = conditionMessage)
  expect_match(m, "address service of the IDE (https://direcciones.ide.uy)", fixed = TRUE)
  expect_match(m, "the address 'Av. 18 de julio 1453, Montevideo, Montevideo'", fixed = TRUE)
  expect_match(m, "Could not resolve host", fixed = TRUE)
  m <- tryCatch(reverse_ide_uy(unas_coordenadas), error = conditionMessage)
  expect_match(m, "address service of the IDE (https://direcciones.ide.uy)", fixed = TRUE)
  expect_match(m, "the coordinates lat -34.77882, lon -56.06476", fixed = TRUE)
  expect_match(m, "Could not resolve host", fixed = TRUE)
})

test_that("una respuesta vacia o que no es una lista de resultados da un error que lo dice", {
  # Con un departamento que no existe, el servicio contesta "[]".
  respuesta <- "[]"
  local_mocked_bindings(has_internet = function() TRUE, leer_url = function(url) respuesta)
  expect_error(geocode_ide_uy(una_direccion),
               "found nothing for the address 'Av. 18 de julio 1453, Montevideo, Montevideo'",
               fixed = TRUE)
  expect_error(reverse_ide_uy(unas_coordenadas), "found nothing for the coordinates", fixed = TRUE)
  respuesta <- "<html><body>Service Unavailable</body></html>"
  expect_error(geocode_ide_uy(una_direccion), "but not with a list of results", fixed = TRUE)
  expect_error(reverse_ide_uy(unas_coordenadas), "but not with a list of results", fixed = TRUE)
})

test_that("con una respuesta como las del servicio, se usa el primer resultado", {
  # Recortes de respuestas reales del servicio, con dos resultados cada una.
  respuesta <- paste0('[{"puntoX":-56.1849,"puntoY":-34.9052,"idTipoClasificacion":1,"error":""},',
                      '{"puntoX":-56.149,"puntoY":-34.9013,"idTipoClasificacion":1,"error":""}]')
  local_mocked_bindings(has_internet = function() TRUE, leer_url = function(url) respuesta)
  r <- geocode_ide_uy(una_direccion)
  expect_equal(r$x, -56.1849)
  expect_equal(r$y, -34.9052)
  respuesta <- paste0('[{"address":"20 DE JULIO 82","nomVia":"20 DE JULIO","portalNumber":82,',
                      '"localidad":"MONTEVIDEO","departamento":"MONTEVIDEO","km":0.0},',
                      '{"address":"OTRA 1","nomVia":"OTRA"}]')
  r <- reverse_ide_uy(unas_coordenadas)
  expect_equal(r$address, "20 DE JULIO 82")
  expect_equal(r$portalNumber, 82)
  expect_true(is.na(r$letra))
})
