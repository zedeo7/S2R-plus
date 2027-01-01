* The test creates the input dataset in its working directory.
version 19
local input "observations.dta"
use "`input'", clear
generate double z = x * 2
replace z = z + 1 if x >= 5 in 1/5
quietly summarize z if x >= 2 in 1/5
regress y x if x <= 5
predict double fitted, xb
