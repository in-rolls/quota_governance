# Run from the repository root, with --check to detect stale results.
effects <- function(name) {
    read.csv(file.path("tabs", paste0(name, "_effects.csv")))
}

up <- effects("up_pai")
raj <- effects("raj_pai")
bmc <- effects("bmc_praja")
stopifnot(
    identical(up$pai_year, c("2023-2024", "2022-2023")),
    identical(raj$pai_year, up$pai_year),
    identical(bmc$n, c(605L, 378L, 378L, 371L)),
    identical(bmc$outcome, paste0("an_rating_index", c(14, 18, 14, 14)))
)

path <- "README.md"
doc <- readLines(path)
replace_block <- function(doc, label, lines) {
    begin <- which(doc == paste0("<!-- ", label, ":start -->"))
    end <- which(doc == paste0("<!-- ", label, ":end -->"))
    stopifnot(length(begin) == 1L, length(end) == 1L, begin < end)
    c(doc[seq_len(begin)], lines, doc[seq.int(end, length(doc))])
}

# Report points for PAI and control-group SDs for Mumbai in the summary.
updated <- replace_block(doc, "estimates", c(
    sprintf(
        "The UP estimate is %.2f points, with a 95%% confidence interval from %.2f to %.2f.",
        up$strata_adjusted_difference[1], up$hc2_conf_low[1], up$hc2_conf_high[1]
    ),
    sprintf(
        "The Rajasthan estimate is %.2f points, with an interval from %.2f to %.2f.",
        raj$effect_points[1], raj$hc2_conf_low[1], raj$hc2_conf_high[1]
    ),
    sprintf(
        "In Mumbai, residents rate councillors in reserved wards %.3f control-group",
        bmc$difference_sd[1]
    ),
    sprintf(
        "standard deviations higher on a 14-item index, with an interval from %.3f to %.3f.",
        bmc$hc2_conf_low_sd[1], bmc$hc2_conf_high_sd[1]
    )
))

row <- function(name, outcome, data, point, std) {
    sprintf(
        "| %s | %s | %.2f | [%.2f, %.2f] | %.3f | %s |",
        name, outcome, point, data$hc2_conf_low, data$hc2_conf_high,
        std, format(data$n, big.mark = ",")
    )
}
updated <- replace_block(updated, "results", c(
    "| State | Outcome | Estimate | 95% CI | Control SDs | Sample |",
    "|---|---|---:|---:|---:|---:|",
    row("Uttar Pradesh", "PAI 2.0", up[1, ], up$strata_adjusted_difference[1], up$difference_sd[1]),
    row("Rajasthan", "PAI 2.0", raj[1, ], raj$effect_points[1], raj$effect_sd[1]),
    row("Mumbai (BMC)", "Praja 14-item rating index", bmc[1, ],
        bmc$strata_adjusted_difference[1], bmc$difference_sd[1]),
    "",
    sprintf(
        "The exploratory Rajasthan PAI 1.0 estimate is %.2f points (95%% CI %.2f to %.2f).",
        raj$effect_points[2], raj$hc2_conf_low[2], raj$hc2_conf_high[2]
    ),
    sprintf(
        "The Mumbai fixed-count permutation test gives p = %.3f for the pooled comparison.",
        bmc$randomization_p_value[1]
    ),
    sprintf(
        "In 2012 and 2017 alone, the 14-item estimate is %.3f control-group standard deviations.",
        bmc$difference_sd[3]
    ),
    sprintf(
        "Comparing within caste categories gives %.3f (95%% CI %.3f to %.3f) in %d wards.",
        bmc$difference_sd[4], bmc$hc2_conf_low_sd[4], bmc$hc2_conf_high_sd[4], bmc$n[4]
    )
))

if ("--check" %in% commandArgs(trailingOnly = TRUE)) {
    if (!identical(doc, updated)) {
        stop("README results differ from the tables. Run Rscript scripts/04_readme.R.")
    }
} else {
    writeLines(updated, path)
}
