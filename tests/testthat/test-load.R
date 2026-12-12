context("Testing load_geouy")

test_that("connections working", {
  skip_if_offline()
  skip_on_cran()
  
  # Una capa de cada rama de load_geouy(): "Secciones" viene por WFS y "Deptos"
  # por zip. Antes la del zip salia del servidor de Ambiente, que no manda la
  # cadena de certificados: ninguna herramienta que los verifique puede entrar,
  # asi que el test fallaba por algo ajeno al paquete y ademas no cubria lo que
  # queria cubrir.
  testthat::expect_is(load_geouy("Secciones"), "sf")
  testthat::expect_is(load_geouy("Deptos"), "sf")
  # testthat::expect_is(load_geouy("Centros poblados pg"), "sf")
})

test_that("crs parameter working", {
  skip_if_offline()
  skip_on_cran()
  
  testthat::expect_error(load_geouy("Deptos", folder = 1))
  testthat::expect_error(load_geouy("Deptos", folder = c("c://", "c://")))
  
  a <- load_geouy("Secciones", crs = 4326)
  a1 <- sf::st_crs(a)
  testthat::expect_equal(a1[1], list(input = "EPSG:4326"))
  a <- load_geouy("Secciones", crs = 32721)
  a1 <- sf::st_crs(a)
  testthat::expect_equal(a1[1], list(input = "EPSG:32721"))
  })
test_that("load_geouy corta con el nombre de capa equivocado", {
  # El stop() estaba envuelto en try(), asi que se imprimia el mensaje pero la
  # funcion seguia, el filtro no dejaba ninguna fila y el error que llegaba al
  # usuario era "argumento tiene longitud cero". No hace falta conexion: la
  # validacion corre antes de salir a la red.
  expect_error(load_geouy("No existe esta capa"),
               "name of the geometry you will load is not correct")
})

test_that("load_geouy no baja una capa distinta de la pedida", {
  # Con dos capas, la condicion del if fallaba por longitud, el try() se tragaba
  # ese error tambien, y el filtro de abajo reciclaba: load_geouy(c("Peajes",
  # "Rutas")) devolvia Rutas sin avisar nada. Entra en la misma guarda que el
  # nombre equivocado, con el mismo mensaje.
  expect_error(load_geouy(c("Peajes", "Rutas")),
               "name of the geometry you will load is not correct")
})

test_that("load_geouy culpa al directorio y no al servidor cuando el folder no sirve", {
  # dir.create() estaba envuelto en try(), que tapaba tanto "ya existe" -que es
  # lo que se queria tapar- como "no se puede crear". Pasandole un archivo en
  # lugar de un directorio, la descarga fallaba despues y el mensaje decia que
  # el servidor no habia devuelto un zip, que es exactamente al reves.
  # Corre en CRAN y sin simular la conexion: la carpeta se valida antes de
  # mirarla, asi que sin red tambien tiene que decir que es el directorio.
  archivo <- tempfile()
  file.create(archivo)
  on.exit(unlink(archivo), add = TRUE)
  expect_error(load_geouy("Deptos", folder = archivo), "valid directory")
})

test_that("load_geouy crea la carpeta que todavia no existe, sin avisar que no existe", {
  # normalizePath() avisaba que la carpeta no existia justo antes de que la
  # funcion la creara. Sin red: lo que se baja no es un zip, y alcanza.
  local_mocked_bindings(has_internet = function() TRUE)
  local_mocked_bindings(download.file = function(url, destfile, ...) {
    writeLines("no es un zip", destfile)
    0L
  })
  raiz <- tempfile("carpeta-nueva-")
  on.exit(unlink(raiz, recursive = TRUE), add = TRUE)
  carpeta <- file.path(raiz, "capas")
  avisos <- character()
  expect_error(
    withCallingHandlers(
      suppressMessages(load_geouy("Deptos", folder = carpeta)),
      warning = function(w) {
        avisos <<- c(avisos, conditionMessage(w))
        invokeRestart("muffleWarning")
      }),
    "not with a zip containing a shapefile")
  expect_true(dir.exists(carpeta))
  # El aviso de normalizePath() nombraba la carpeta; el de unzip(), no.
  expect_false(any(grepl(basename(raiz), avisos, fixed = TRUE)))
})

test_that("ninguna capa se lee de la carpeta de exportaciones del MIDES", {
  # /2shp/out/ es donde el portal deja lo que alguien exporta: los zip aparecen
  # y se borran. Diez capas apuntaban ahi y dejaron de responder todas juntas.
  expect_false(any(grepl("/2shp/out/", geouy::metadata$url, fixed = TRUE)))
})

test_that("Educacion secundaria y UTU, que se leen del WFS, traen el codigo y el nombre declarados", {
  skip_if_offline()
  skip_on_cran()
  md <- geouy::metadata
  for (capa in c("Educacion secundaria", "UTU")) {
    fila <- md[md$capa == capa, ]
    a <- load_geouy(capa)
    # Hay liceos y UTU en los 19 departamentos: menos de 100 filas seria otra
    # capa, o una respuesta cortada.
    expect_gt(nrow(a), 100)
    expect_true(all(sf::st_geometry_type(a) == "POINT"), info = capa)
    expect_true(all(c(fila$cod, fila$name) %in% names(a)), info = capa)
    expect_equal(anyDuplicated(a[[fila$cod]]), 0, info = capa)
    # Con el codigo y el nombre declarados, where_uy() encuentra el primero. El
    # nombre puede repetirse; el codigo no.
    expect_equal(nrow(where_uy(capa, d = "cod", e = a[[fila$cod]][1])), 1, info = capa)
    expect_gte(nrow(where_uy(capa, d = "name", e = a[[fila$name]][1])), 1)
  }
})
