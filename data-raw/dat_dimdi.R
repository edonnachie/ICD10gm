source(here::here("data-raw/lib_dimdi_import.R"))

year_range <- 2004:2026

## Read in files ----
purrr::walk(year_range, extract_icd_meta_files)
icd_meta_codes <- purrr::map_df(year_range, read_icd_codes)
icd_meta_blocks <- purrr::map_df(year_range, read_icd_blocks)
icd_meta_chapters <- purrr::map_df(year_range, read_icd_chapters)
icd_meta_transition <- purrr::map_df(year_range[-1], read_icd_transitions)

# Create new fields
icd_meta_chapters <- within(icd_meta_chapters, chapter_roman <- as.roman(chapter))[, c(1, 2, 4, 3)]

icd_meta_blocks <- within(icd_meta_blocks,
                          group_id <- ifelse(!is.na(icd_block_last),
                                             paste(icd_block_first, icd_block_last, sep = "-"),
                                             icd_block_first)
                          )

icd_meta_codes <- within(icd_meta_codes, icd3 <- substr(icd_sub, 1, 3))


## Convert all labels to UTF-8 ----
# The source files changed encoding over time:
#   2004:      CP850 (DOS)
#   2005-2009: latin1
#   2010-:     UTF-8
# Labels are converted according to the year of the file they came from.
# Strings must not be modified bytewise, as this corrupts valid UTF-8
# (e.g. the second byte of "Ä").

cleanup_utf8 <- function(str, year) {
  # Discard any encoding marks set on import and work from the raw bytes
  Encoding(str) <- "unknown"
  from <- ifelse(year == 2004, "CP850", ifelse(year < 2010, "latin1", "UTF-8"))
  for (enc in unique(from)) {
    i <- which(from == enc)
    str[i] <- iconv(str[i], from = enc, to = "UTF-8")
  }
  stopifnot(all(validUTF8(str)))
  str
}

icd_meta_codes <- within(icd_meta_codes, {
  label <- cleanup_utf8(label, year)
  label_icd3 <- cleanup_utf8(label_icd3, year)
  label_icd4 <- cleanup_utf8(label_icd4, year)
  label_icd5 <- cleanup_utf8(label_icd5, year)
})

icd_meta_blocks$block_label <- cleanup_utf8(icd_meta_blocks$block_label, icd_meta_blocks$year)
icd_meta_chapters$chapter_label <- cleanup_utf8(icd_meta_chapters$chapter_label, icd_meta_chapters$year)


icd_meta_transition <- within(icd_meta_transition, {
	icd_kapitel <- substr(icd_to, 1, 1)
	icd3 <- substr(icd_to, 1, 3)
	change <- (icd_to != icd_from)
	change_3 <- (substr(icd_from, 1, 3) != substr(icd_to, 1, 3))
	change_4 <- (substr(icd_from, 1, 4) != substr(icd_to, 1, 3) &! change_3)
	change_5 <- (substr(icd_from, 1, 5) != substr(icd_to, 1, 5) &! change_3 &! change_4)
})


## Additions not included in the official download file ----

## Read and prepare list of code additions
icd_meta_codes_additions <- jsonlite::read_json(
  here::here("data-raw/additions/icd_meta_codes_additions.json"),
  simplifyVector = TRUE)
icd_meta_codes_additions <- tidyr::nest(icd_meta_codes_additions,
                                        meta = -c(year, icd_sub))

## Function to update codes
update_codes <- function(code_additions, icd_meta_codes) {
  for (i in 1:nrow(code_additions)) {
    meta_code <- code_additions[i, "meta"][[1]][[1]]
    i_code <- which(paste(icd_meta_codes$year, icd_meta_codes$icd_sub) ==
                      paste(code_additions[i, "year"], code_additions[i, "icd_sub"]))
    icd_meta_codes[i_code, names(meta_code)] <- meta_code
  }
  return(icd_meta_codes)
}
icd_meta_codes <- update_codes(icd_meta_codes_additions, icd_meta_codes)

### Note: Transitions are included in the official downloads

## Save ----
usethis::use_data(
  icd_meta_codes,
  icd_meta_blocks,
  icd_meta_chapters,
  icd_meta_transition,
  overwrite = TRUE,
  compress = "xz")
