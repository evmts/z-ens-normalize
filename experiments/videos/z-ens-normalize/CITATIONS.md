# Citations

Everything was read anonymously on 25 December 2026 (UTC). "Commit date" is the
timestamp in the GitHub source archive (`codeload.github.com/<repo>/tar.gz/<sha>`).

| Claim | Primary source | Source date |
| --- | --- | --- |
| Repository state, line numbers, code excerpts, contributor rules | `evmts/z-ens-normalize@2c1c284c753ffbe874ecbb48eb54ac7e81a8616b` (main) | 2026-12-18 |
| 38,613 cases: 21,466 valid, 17,147 errors | `test-data/ensip15-tests.json` at that commit, excluding its first (version) entry | built 2025-09-14 |
| Fixture file identical to the reference | `validate/tests.json` in `adraffy/ens-normalize.js@0ac72cfcf5a08f3b2b32bd380eccff455cb65a69`; both SHA-256 `7b20fb69f190c07f…` | 2026-12-08 |
| JavaScript README lists this project for Zig | `README.md:12`, same `ens-normalize.js` commit | 2026-12-08 |
| ENSIP-15 is final | `ensips/15.md`, `ensdomains/ensips@6627f1f9f2816fbb44f9c39afab8f336a43e1930` | 2026-12-08 |
| ENS looks names up by hash of the normalized name | ENSIP-1, linked from `ensips/15.md` | same |
| Voltaire's Zig package pins `13d4a04…` | `build.zig.zon:53-55` and `packages/voltaire-zig/src/primitives/Ens/ens.zig`, `evmts/voltaire@2337cfadc6ea40b7f52bf1c24297027d1b24b10f` | 2026-12-19 |
| Voltaire's TypeScript package uses `@adraffy/ens-normalize` | `packages/voltaire-ts/src/primitives/Ens/wasm.mdx`, same commit | 2026-12-19 |
| Pinned snapshot and its line counts | `evmts/z-ens-normalize@13d4a04f2be12f8988735d989c653f4f6cad68f3` | 2026-11-24 |
| 37,318,733 monthly downloads of `@adraffy/ens-normalize` | `registry.npmjs.org/-/v1/search?text=z-ens-normalize`, field `downloads.monthly` | 2026-12-25 |
| 3,159 monthly downloads of `@tevm/voltaire` | `registry.npmjs.org/-/v1/search?text=@tevm/voltaire` | 2026-12-25 |
| ethers 6.18.0 → `@adraffy/ens-normalize`; viem 2.58.15 → ox 0.16.9 → same | `registry.npmjs.org/{ethers/latest,viem/latest,ox/0.16.9}` | 2026-12-25 |
| 170,756 all-time downloads of `ens-normalize-rs` | `crates.io/api/v1/crates?q=ens-normalize` | 2026-12-25 |
| PyPI gives no download count | `pypi.org/pypi/ens-normalize/json` (`downloads` fields are -1) | 2026-12-25 |
| Go module v0.1.1; proxy has no counts | `proxy.golang.org/github.com/adraffy/go-ens-normalize/@latest` | 2026-12-25 |
| Tutorial output, trace values, benchmark, test results | Local runs with zig 0.16.0; captures in `data/` | 2026-12-25 |

npm and crates.io count downloads, including automated ones, not people.

## Unavailable

- GitHub stars, forks, issues, pull request details and CI results: `api.github.com` refused
  this repository in the authoring session.
- Downloads of z-ens-normalize: Zig packages are fetched by URL; no registry counts them.
- Number of users, and use outside the evmts organization: no primary source found.
