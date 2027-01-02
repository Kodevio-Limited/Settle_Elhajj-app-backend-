"""Map official source publisher/title text to trusted root URLs (no guessing deep links)."""
from datetime import date

GENERIC = "https://www.canada.ca/en.html"


def official_url(publisher, title=""):
    text = f"{publisher or ''} {title or ''}".lower()
    rules = [
        (("canada.ca", "cra", "canada child", "child benefit", "gst", "trillium", "canada learning",
          "oas", "old age", "ei ", "employment insurance", "passport", "service canada", "sin",
          "social insurance", "cfib", "canadian dental", "dental care plan", "health care connect"),
         "https://www.canada.ca/en.html"),
        (("ircc", "immigration", "refugee", "pr card", "permanent resident", "citizenship", "study permit",
          "work permit", "express entry", "pre-arrival"), "https://www.canada.ca/en/immigration-refugees-citizenship.html"),
        (("ontario.ca", "ontario", "serviceontario", "ohip", "ohrc", "health811", "driveTest", "drive test",
          "osap", "earlyon", "ontario works", "tenant", "landlord", "ltre", "trillium", "astec"),
         "https://www.ontario.ca/page/government-ontario"),
        (("cra", "canada revenue"), "https://www.canada.ca/en/revenue-agency.html"),
        (("canada.ca",), "https://www.canada.ca/en.html"),
        (("vancouver", "bc gov", "british columbia", "gov.bc.ca", "icbc", "msp", "workbc"),
         "https://www2.gov.bc.ca/"),
        (("quebec", "quebec.ca", "ramq", "revenue québec", "revenue quebec", "gouv.qc.ca"),
         "https://www.quebec.ca/en"),
        (("manitoba", "manitoba.ca", "mb health"), "https://www.gov.mb.ca/"),
        (("driver", "drivetest", "mto"), "https://www.ontario.ca/page/driver-testing"),
        (("school board", "peel district", "ddsb", "tdsb", "york region"), "https://www.ontario.ca/page/education"),
        (("job bank", "jobbank"), "https://www.jobbank.gc.ca/"),
        (("211", "211 ontario"), "https://211ontario.ca/"),
        (("settlement.org",), "https://settlement.org/"),
    ]
    for keys, url in rules:
        if any(k in text for k in keys):
            if "cra" in text or "revenue" in text:
                return "https://www.canada.ca/en/revenue-agency.html"
            if "ircc" in text or "immigration" in text or "refugee" in text:
                return "https://www.canada.ca/en/immigration-refugees-citizenship.html"
            return url
    return GENERIC


def default_last_verified():
    return date.today()
