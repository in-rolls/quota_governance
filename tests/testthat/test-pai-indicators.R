library(testthat)

root <- normalizePath(file.path("..", ".."), winslash = "/", mustWork = TRUE)
source(file.path(root, "scripts", "00c_pai_theme8_indicators.R"))

test_that("committed PAI indicator table meets its contract", {
    df <- read_pai_indicators(file.path(root, "docs", "pai_theme8_indicators.csv"))
    expect_equal(nrow(df), 88L)
    counts <- df |> count(.data$pai_version, .data$kind)
    get_n <- function(v, k) counts$n[counts$pai_version == v & counts$kind == k]
    expect_equal(get_n("PAI 1.0", "binary"), 35L)
    expect_equal(get_n("PAI 1.0", "ratio"), 27L)
    expect_equal(get_n("PAI 2.0", "binary"), 23L)
    expect_equal(get_n("PAI 2.0", "ratio"), 3L)
})

test_that("validate_pai_indicators rejects duplicate keys, bad kinds, and row loss", {
    df <- read_pai_indicators(file.path(root, "docs", "pai_theme8_indicators.csv"))
    expect_error(validate_pai_indicators(bind_rows(df, df[1, ])), "not unique")
    bad_kind <- df
    bad_kind$kind[1] <- "percentage"
    expect_error(validate_pai_indicators(bad_kind), "kind outside")
    expect_error(validate_pai_indicators(df[-1, ]), "Indicator counts")
})

test_that("PAI 2.0 page is requested before PAI 1.0 to seed session cookies", {
    calls <- integer()
    fake_fetch <- function(session_id, handle) {
        calls <<- c(calls, as.integer(session_id))
        ""
    }
    pages <- fetch_pai_pages(handle = NULL, fetch_one = fake_fetch)
    expect_equal(calls, c(2L, 1L))
    expect_setequal(names(pages), c("1", "2"))
})

test_that("parse_pai_page and classify_pai_indicator handle portal markup", {
    page <- paste0(
        "<table><tr><td>1</td><td>Mandatory</td>",
        "<td>Percentage of Grievances redressed [469]</td>",
        "<td>Grievances redressed [900]</td><td>Grievances received [901]</td></tr>",
        "<tr><td>2</td><td>Mandatory</td>",
        "<td>Whether Gram Sabha has been conducted [717]</td>",
        "<td>Whether Gram Sabha has been conducted [717]</td><td></td></tr></table>"
    )
    rows <- parse_pai_page(page)
    expect_equal(
        rows$indicator,
        c("Percentage of Grievances redressed [469]", "Whether Gram Sabha has been conducted [717]")
    )
    expect_equal(classify_pai_indicator("Percentage of Grievances redressed", "a", "b"), "ratio")
    expect_equal(classify_pai_indicator("Whether Gram Sabha conducted", "x", "x"), "binary")
    expect_equal(classify_pai_indicator("Number of works monitored", "works", ""), "number")
    expect_equal(
        classify_pai_indicator("Whether ward sabhas held", "sabhas held", "wards"),
        "ratio"
    )
})
