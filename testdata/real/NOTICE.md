# SuiteSparse real matrices

These original Matrix Market files are unmodified SuiteSparse Matrix Collection
(formerly UF Sparse Matrix Collection) copies, downloaded 2026-11-26 from its
University of Florida archive. Original metadata is preserved. The matrices are
**CC-BY 4.0**, per the collection's [license notice](https://sparse.tamu.edu/about#license).
License: <https://creativecommons.org/licenses/by/4.0/>.

| Matrix | Application | Author/date | Source |
|---|---|---|---|
| ash219 | Holland survey least-squares structure | V. Askenazi, 1974 | https://sparse.tamu.edu/HB/ash219 |
| ash331 | Scotland survey least-squares structure | V. Askenazi, 1974 | https://sparse.tamu.edu/HB/ash331 |
| ash608 | England survey least-squares structure | V. Askenazi, 1974 | https://sparse.tamu.edu/HB/ash608 |

Editors: A. Curtis, I. Duff and J. Reid. Collection citations:

- Timothy A. Davis and Yifan Hu (2011), *The University of Florida Sparse Matrix
  Collection*, ACM TOMS 38(1), Article 1. https://doi.org/10.1145/2049662.2049663
- Scott P. Kolodziej et al. (2019), *The SuiteSparse Matrix Collection Website
  Interface*, JOSS 4(35), 1244. https://doi.org/10.21105/joss.01244

The adapter maps columns to unit-weight vertices and nonempty rows to unit-weight
hyperedges, removes duplicate coordinates and ignores stored numeric fields.
Original files are never rewritten; schema 2 records source maps. These are
three related small survey instances, not a representative sample of all domains.

Byte hashes, capacities and archive URLs are in `benchmarks/final-manifest.json`.
Re-fetch/verify: `python scripts/fetch_real.py` (optional `--proxy URL`).
The root Apache-2.0 license covers project code and original synthetic fixtures,
not these matrices.
