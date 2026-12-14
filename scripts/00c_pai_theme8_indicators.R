#!/usr/bin/env Rscript
# Fetch and validate PAI Good Governance (theme 8) indicator lists from the PAI portal.
# Output: docs/pai_theme8_indicators.csv.

suppressPackageStartupMessages({
    library(cli)
    library(curl)
    library(dplyr)
    library(here)
    library(readr)
    library(stringr)
    library(tibble)
    library(xml2)
})

pai_portal_url <- "https://pai.gov.in/MMS/Indicator/Theme-Indicators.aspx"
pai_theme <- 8L
pai_versions <- list(
    `1` = c(version = "PAI 1.0", fiscal_year = "2022-2023"),
    `2` = c(version = "PAI 2.0", fiscal_year = "2023-2024")
)
pai_fetch_order <- c(2L, 1L)
pai_expected_counts <- c(`PAI 1.0` = 62L, `PAI 2.0` = 26L)
pai_expected_shared_ids <- 10L
pai_columns <- c(
    "pai_version", "fiscal_year", "indicator_id", "mandatory", "kind",
    "indicator", "numerator", "denominator", "source_url", "retrieved_utc"
)
pai_numeric_re <- paste0(
    "^(number of|no\\. of|total |percentage|share of|ratio of|rate of",
    "|drop-?out rate|average)"
)

fetch_pai_page <- function(session_id, handle) {
    url <- sprintf("%s?t=%d&s=%d", pai_portal_url, pai_theme, as.integer(session_id))
    res <- curl_fetch_memory(url, handle = handle)
    rawToChar(res$content)
}

fetch_pai_pages <- function(
    handle = new_handle(useragent = "Mozilla/5.0", cookiefile = ""),
    fetch_one = fetch_pai_page
) {
    stopifnot(setequal(as.character(pai_fetch_order), names(pai_versions)))
    out <- list()
    for (sid in pai_fetch_order) {
        out[[as.character(sid)]] <- fetch_one(sid, handle)
    }
    out
}

parse_pai_page <- function(page_html) {
    doc <- read_html(page_html)
    tr_nodes <- xml_find_all(doc, ".//tr")
    rows <- lapply(tr_nodes, function(tr) {
        cells <- xml_text(xml_find_all(tr, "./td"))
        cells <- str_squish(cells)
        if (length(cells) == 5L) {
            tibble(
                mandatory = cells[2],
                indicator = cells[3],
                numerator = cells[4],
                denominator = cells[5]
            )
        }
    })
    bind_rows(rows)
}

classify_pai_indicator <- function(indicator, numerator, denominator) {
    if (nzchar(denominator) && tolower(denominator) != tolower(numerator)) {
        return("ratio")
    }
    if (grepl(pai_numeric_re, indicator, ignore.case = TRUE)) {
        return("number")
    }
    "binary"
}

build_pai_indicators <- function(pages, retrieved_utc) {
    rows <- list()
    for (sid_chr in names(pages)) {
        meta <- pai_versions[[sid_chr]]
        parsed <- parse_pai_page(pages[[sid_chr]])
        seen <- integer()
        for (i in seq_len(nrow(parsed))) {
            ind <- parsed$indicator[i]
            m <- str_match(ind, "\\s*\\[(\\d+)\\]\\s*$")
            if (is.na(m[1, 2])) {
                stop(meta["version"], ": indicator without an id: ", ind, call. = FALSE)
            }
            ind_id <- as.integer(m[1, 2])
            if (ind_id %in% seen) next
            seen <- c(seen, ind_id)
            strip_id <- function(x) sub("\\s*\\[\\d+\\]\\s*$", "", x)
            nm <- strip_id(ind)
            num <- strip_id(parsed$numerator[i])
            den <- strip_id(parsed$denominator[i])
            rows[[length(rows) + 1L]] <- tibble(
                pai_version = unname(meta["version"]),
                fiscal_year = unname(meta["fiscal_year"]),
                indicator_id = ind_id,
                mandatory = parsed$mandatory[i],
                kind = classify_pai_indicator(nm, num, den),
                indicator = nm,
                numerator = num,
                denominator = den,
                source_url = sprintf("%s?t=%d&s=%s", pai_portal_url, pai_theme, sid_chr),
                retrieved_utc = retrieved_utc
            )
        }
    }
    bind_rows(rows) |> arrange(.data$pai_version, .data$indicator_id)
}

validate_pai_indicators <- function(df) {
    if (!identical(names(df), pai_columns)) {
        stop("Unexpected columns: ", paste(names(df), collapse = ", "), call. = FALSE)
    }
    if (!is.integer(df$indicator_id)) stop("indicator_id must be integer", call. = FALSE)
    if (anyDuplicated(df[c("pai_version", "indicator_id")])) {
        stop("(pai_version, indicator_id) is not unique", call. = FALSE)
    }
    if (anyNA(df)) stop("Missing values are not allowed", call. = FALSE)
    req <- c("indicator", "numerator", "source_url", "retrieved_utc")
    if (any(vapply(df[req], function(col) any(!nzchar(col)), logical(1)))) {
        stop("Required columns must be filled", call. = FALSE)
    }
    if (!all(df$kind %in% c("ratio", "number", "binary"))) {
        stop("kind outside allowed values", call. = FALSE)
    }
    if (!all(df$mandatory %in% c("Mandatory", "Optional"))) {
        stop("mandatory outside allowed values", call. = FALSE)
    }
    if (any(df$kind == "ratio" & !nzchar(df$denominator))) {
        stop("A ratio indicator lacks a denominator", call. = FALSE)
    }
    counts <- setNames(as.integer(table(df$pai_version)), names(table(df$pai_version)))
    if (!identical(counts[names(pai_expected_counts)], pai_expected_counts)) {
        stop("Indicator counts differ from contract", call. = FALSE)
    }
    id_v1 <- unique(df$indicator_id[df$pai_version == "PAI 1.0"])
    id_v2 <- unique(df$indicator_id[df$pai_version == "PAI 2.0"])
    if (length(intersect(id_v1, id_v2)) != pai_expected_shared_ids) {
        stop("Shared indicator count differs from contract", call. = FALSE)
    }
    for (col in c("fiscal_year", "source_url")) {
        n_u <- df |> summarise(n = n_distinct(.data[[col]]), .by = "pai_version")
        if (any(n_u$n != 1L)) stop(col, " must be constant within a version", call. = FALSE)
    }
    df
}

read_pai_indicators <- function(path = here("docs", "pai_theme8_indicators.csv")) {
    df <- read_csv(
        path,
        col_types = cols(
            pai_version = col_character(),
            fiscal_year = col_character(),
            indicator_id = col_integer(),
            mandatory = col_character(),
            kind = col_character(),
            indicator = col_character(),
            numerator = col_character(),
            denominator = col_character(),
            source_url = col_character(),
            retrieved_utc = col_character()
        ),
        na = character()
    )
    validate_pai_indicators(df)
}

main <- function() {
    cli_h1("00c_pai_theme8_indicators: fetch and validate PAI Theme 8 indicators")
    retrieved <- format(as.POSIXct(Sys.time(), tz = "UTC"), "%Y-%m-%dT%H:%M:%SZ")
    pages <- fetch_pai_pages()
    df <- validate_pai_indicators(build_pai_indicators(pages, retrieved))
    out_path <- here("docs", "pai_theme8_indicators.csv")
    dir.create(dirname(out_path), showWarnings = FALSE, recursive = TRUE)
    write_csv(df, out_path)
    cli_alert_success("Wrote {nrow(df)} rows to {.path docs/pai_theme8_indicators.csv}")
}

if (sys.nframe() == 0L) main()
