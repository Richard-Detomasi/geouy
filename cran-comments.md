## Resubmission after the review of 2026-12-11

The review of 0.3.0 on 2026-12-11 asked to replace `\dontrun{}` with
`\donttest{}` in the example of `tiles_geouy()`, which downloads data. It is
now in `\donttest{}`, inside `try()`, and reports with `message()` when the
service does not answer. It downloads one orthophoto tile of 8.8 MB, instead of
the 66.7 MB tile of the previous example.

The version goes from 0.3.0 to 0.3.1, since the policy prefers a new version
number for each submission.

Changes since the submission of 0.3.0:

* Nine layers were removed from `metadata`: eight that the MIDES no longer
  publishes, and `Zonas URB INT 2004`, of which the server only has 6 zones.
  Two other MIDES layers, `Educacion secundaria` and `UTU`, are now read from
  its WFS.
* `load_geouy()` gains an optional cache, off by default (`cache = FALSE`).
  When it is turned on, the layers are saved in
  `tools::R_user_dir("geouy", "cache")`, and the package manages that folder.
  The first time the cache is used in a session and each time a layer is
  saved, it deletes copies saved more than 90 days ago, or more than the days
  of `geouy.cache_days` if that is more, and copies of layers that are no
  longer in `metadata` or that it now defines differently. Files left by an
  interrupted write are deleted at those same moments once they are more than
  a day old, so as not to remove those of another session that is saving at
  that moment. It only deletes files with the names it gives them, and
  `clear_cache_geouy()` deletes all the copies. No example, test or vignette
  uses the user's cache folder: the example of `cache_geouy()` and the tests
  use folders under `tempdir()`. `R CMD check --as-cran --run-donttest` with
  `HOME` set to an empty folder leaves nothing in it, and with a cache folder
  already in place under `HOME` leaves it as it was.
* The examples that download data now download light layers, so that each one
  takes a few seconds; the example of `load_geouy()` took more than a minute.
* `geocode_ide_uy()` and `reverse_ide_uy()` stop with an informative message
  when the address service does not answer.
* The DOI link of the README pointed to an address of Zenodo that no longer
  resolves (the URL check reported it as 404); it now points to doi.org.

## Resubmission after the review of 2026-11-04

This resubmission addresses the review of 2026-11-04:

* `pipe.Rd` now has `\value`, as requested, together with `\arguments`. They
  were added as roxygen2 tags in `R/utils.R` and the `.Rd` files were rendered
  again with `roxygenize()`.

Following the CRAN Cookbook, we also:

* rewrote the `\value` of `add_geom()`, which said `data.frame` while the
  function returns an `sf` object, and corrected that of `where_uy()`;
* explained the acronyms of the public institutions ('IDE', 'INE' and
  'MIDES') in the Description field;
* fixed the package help page (`geouy.Rd`), which showed a stray `"_PACKAGE"`
  and now has `\docType{package}`;
* replaced `T` and `F` with `TRUE` and `FALSE` in the tests and the vignette;
* gave the help pages proper titles;
* made the examples that use remote services report the error with
  `message()` when a service fails, instead of doing nothing;
* silenced the output of `sf::st_read()` and `utils::download.file()`, which
  `suppressMessages()` could not silence; what the functions report goes
  through `message()`;
* made `load_geouy()` and `tiles_geouy()` check the `folder` argument before
  the internet connection. Two tests that run on CRAN check that argument, and
  without internet access they failed;
* changed the tests that mocked functions of 'utils', 'curl' and 'sf' so that
  they mock the bindings imported into geouy instead, without modifying the
  namespaces of those packages.

## Resubmission of an archived package

geouy was archived on 2025-08-20, at version 0.2.8; this submission is version
0.3.0. The problem was the additional check with `--run-donttest`, where the
example of `plot_geouy()` failed with the error `bad error message`. It had two
causes:

* The example plotted a column of a remote layer, the MIDES `Secciones` WFS
  layer, which was republished with the 2023 census and no longer included that
  column.
* The validation that caught the missing column built its message by
  interpolating the whole `sf` object with `glue()`. As `glue()` is vectorised,
  it produced one message per column of the layer instead of a single one.

In this version:

* The example of `plot_geouy()` no longer downloads anything: it draws a few
  zones built in the example itself, and is no longer in `\donttest{}`.
* Every example that accesses a remote service and is run by the check is in
  `\donttest{}` and wraps the whole remote operation in `try()`, including
  those that download twice, so a change or an outage on the server cannot make
  the check fail.
* When a download or a read fails, `load_geouy()`, which the other functions
  that load layers use, stops with a message that names the layer and the
  server, instead of an unrelated error from further down.
* The two validation messages that interpolated a whole `sf` object no longer do
  so.
* A download or a read is attempted up to three times in normal use, but only
  once while `R CMD check` runs, so a remote service that is down does not make
  the check slower.
* The tests are now included in the package. Those that access a remote
  service are skipped on CRAN, so only the ones that need no network run there.

## R CMD check results

0 errors | 0 warnings | 1 note

* checking CRAN incoming feasibility ... NOTE

  Maintainer: 'Richard Detomasi <richard.detomasi@gmail.com>'

  New submission

  Package was archived on CRAN

  CRAN repository db overrides:
    X-CRAN-Comment: Archived on 2025-08-20 as issues were not corrected
      despite reminders.

With `--run-donttest`, no example takes more than 5 seconds in our runs from
Uruguay: the longest is `tiles_geouy()`, with 1.9 seconds of CPU and 3.3 of
elapsed time, and all of them together take 13 seconds of CPU and 23 of
elapsed time. Those that download data depend on the response time of the
remote servers. Without network access the check also gives no errors or
warnings: the examples report the failure with `message()`.

## Test environments

* local: Pop!_OS 22.04 (Ubuntu-based), R 4.6.2, with
  `--as-cran --run-donttest`, with and without network access

## Downstream dependencies

There are currently no downstream dependencies on CRAN. 'ech', which imports
geouy, was archived on the same day because of that dependency.
