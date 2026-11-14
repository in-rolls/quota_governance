# 01b_raj_treatment_prepare.R
# Prepare the 2015-2020 Rajasthan reservation panel and linkage fields.
# Output: data/quota_representation/quota_representation_gp_raj_2015_2020.parquet,
#         data/quota_representation/quota_representation_profile.csv

library(here)
library(dplyr)
library(arrow)

source(here("scripts", "00_config.R"))
source(here("scripts", "00_utils.R"))

message("Reading the Rajasthan reservation panel")
raj_file <- function(rel) resolve_election_file("local_elections_rajasthan", rel)
# The panel is keyed by its 2020 name; LGD codes are published per source record.
codes <- read_parquet(raj_file("data/release/linkage/sarpanch_lgd.parquet")) |>
    select(source_id_2020 = "source_id", "lgd_gp_code", "lgd_basis")
directory <- readr::read_csv(
    raj_file("data/reference/geography/lgd_raj_block_gp.csv"),
    show_col_types = FALSE
) |>
    select(
        lgd_gp_code = "gp_code", lgd_gp_name = "gp_name", lgd_block_code = "block_code",
        lgd_block_name = "block_name", lgd_district = "zila_name"
    )
panel <- read_parquet(raj_file("data/release/linkage/sarpanch_2015_2020.parquet")) |>
    left_join(codes, by = "source_id_2020", relationship = "many-to-one") |>
    left_join(directory, by = "lgd_gp_code", relationship = "many-to-one") |>
    transmute(
        election_gp_key = .data$match_key_2020,
        raw_district_2020 = .data$district_std_2020,
        raw_block_2020 = .data$samiti_std_2020,
        raw_gp_name_2020 = .data$gp_std_2020,
        raw_women_reserved_2015 = .data$reserved_woman_2015,
        raw_women_reserved_2020 = .data$reserved_woman_2020,
        raw_caste_reservation_2020 = .data$reserved_caste_2020,
        raw_lgd_gp_code = as.character(.data$lgd_gp_code),
        raw_lgd_gp_name = .data$lgd_gp_name,
        raw_lgd_block_code = as.character(.data$lgd_block_code),
        raw_lgd_block_name = .data$lgd_block_name,
        raw_lgd_district = .data$lgd_district,
        raw_lgd_basis = .data$lgd_basis,
        an_women_reserved = as.integer(.data$reserved_woman_2020),
        assignment_stratum = paste(
            .data$district_std_2020,
            .data$samiti_std_2020,
            .data$reserved_caste_2020,
            sep = "__"
        ),
        election_district_std = normalize_name(.data$district_std_2020),
        election_block_std = normalize_name(.data$samiti_std_2020),
        election_gp_name_std = normalize_name(.data$gp_std_2020),
        lgd_district_std = normalize_name(.data$lgd_district),
        lgd_block_std = normalize_name(.data$lgd_block_name),
        lgd_gp_name_std = normalize_name(.data$lgd_gp_name)
    )

assert_unique(panel, "election_gp_key", "Rajasthan election panel")
assert_binary(panel$an_women_reserved, "an_women_reserved")

profile <- panel |>
    summarise(
        rows = n(),
        unique_election_gps = n_distinct(.data$election_gp_key),
        lgd_gp_codes_nonmissing = sum(!is.na(.data$raw_lgd_gp_code)),
        unique_lgd_gp_codes = n_distinct(.data$raw_lgd_gp_code, na.rm = TRUE),
        women_reserved = sum(.data$an_women_reserved == 1L),
        open = sum(.data$an_women_reserved == 0L),
        assignment_strata = n_distinct(.data$assignment_stratum)
    )

if (profile$rows != 8291L || profile$unique_lgd_gp_codes != 5319L) {
    stop("Rajasthan panel counts differ from the profiled source", call. = FALSE)
}

write_parquet_receipt(
    panel,
    here("data", "quota_representation", "quota_representation_gp_raj_2015_2020.parquet")
)
write_csv_receipt(profile, here("data", "quota_representation", "quota_representation_profile.csv"))
