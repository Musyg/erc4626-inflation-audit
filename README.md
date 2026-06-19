# ERC-4626 Inflation, Demonstration Security Review

![tests](https://github.com/Musyg/erc4626-inflation-audit/actions/workflows/ci.yml/badge.svg)

A self-contained demonstration of a smart-contract security review: a deliberately
vulnerable ERC-4626-style vault, the first-deposit share-inflation attack it allows
(proven with a passing [Foundry](https://book.getfoundry.sh) proof-of-concept), and a
`fixed` branch where the same scenario is neutralised.

> This is a demonstration on intentionally vulnerable code. `MiniVault` was written to
> showcase audit methodology end to end. It is not production code, not a real client
> engagement, and must never be deployed. The finding is a real vulnerability in this
> demo contract, not an invented severity.

## Why this repo exists

Anyone can write "I audit smart contracts" in a bio. This repo shows the work instead:
a target, a concrete finding, an executable proof, and a verified fix. If it isn't
reproducible, it isn't done.

## Repository layout

The review lives across two branches:

| Branch | Contents | What a green `forge test` means |
|--------|----------|---------------------------------|
| `master` | The vulnerable vault and the PoC that exploits it | the attack succeeds, the victim is robbed |
| `fixed`  | The remediated vault and the same scenario | the attack is unprofitable, the victim is made whole |

- `src/MiniVault.sol`, the vault under review
- `test/MiniVault.poc.t.sol`, the proof-of-concept
- `ERC4626_Inflation_Review.pdf`, the full written report

## Finding

| ID | Severity | Summary |
|----|----------|---------|
| H-01 | High | First-deposit share inflation. `totalAssets()` reads the live token balance, so the first depositor mints one share for 1 wei, donates assets directly to inflate the share price, and the next depositor rounds down to dust. The attacker redeems and captures the victim's deposit. |

PoC numbers on `master`: the attacker seeds 1 wei, donates 10,000 ether, the victim
deposits 20,000 ether and receives a single share, the attacker redeems and walks away
with ~5,000 ether of the victim's funds. On `fixed` the same attack costs the attacker
~5,000 ether and the victim recovers ~100% of their deposit.

## Reproduce it

Requires [Foundry](https://book.getfoundry.sh/getting-started/installation).

```bash
git clone https://github.com/Musyg/erc4626-inflation-audit.git
cd erc4626-inflation-audit
forge install

# master: the exploit succeeds
forge test -vv

# fixed: the same attack is neutralised
git checkout fixed
forge test -vv
```

## The fix

The remediated vault adds virtual shares and a virtual asset to every conversion (a
decimals offset). The virtual amounts absorb a direct donation, so the first depositor
can no longer move the exchange rate enough to round a later depositor down to dust.
This is the standard mitigation for the ERC-4626 inflation attack.

## How severity is rated

High: direct, unconditional theft of a depositor's funds by an unprivileged attacker.
The only precondition is ordering, front-running the first genuine deposit. No special
role, no external dependency, no chain-state assumption.
