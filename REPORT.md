# ERC-4626 Inflation, Security Review

**Target:** `MiniVault`, a minimal ERC-4626-style yield vault
**Type:** Demonstration review on intentionally vulnerable code
**Method:** Foundry proof-of-concept, vulnerable branch (`master`) and remediated branch (`fixed`)

This report documents one finding. A passing proof-of-concept reproduces the exploit on
`master`; the same scenario, run against the remediated contract on `fixed`, shows the
attack neutralised.

---

## H-01, First-depositor share inflation (High)

An unprivileged attacker who deposits before the first genuine depositor can steal that
depositor's funds. In the proof-of-concept the attacker invests 10,000 ether plus 1 wei
and walks away with ~15,000 ether, a net theft of ~5,000 ether from a victim who
deposited 20,000 ether. The attack needs no special role, no external dependency, and no
chain-state assumption; only transaction ordering.

### Root cause

The vault derives its exchange rate from the live token balance:

```solidity
function totalAssets() public view returns (uint256) {
    return asset.balanceOf(address(this));
}

function convertToShares(uint256 assets) public view returns (uint256) {
    uint256 supply = totalShares;
    if (supply == 0) {
        return assets;
    }
    return (assets * supply) / totalAssets();
}
```

Because `totalAssets()` reads `balanceOf(address(this))`, anyone can raise it with a
direct token transfer that mints no shares. With `totalShares` held at 1, a single
donation moves the price of that one share arbitrarily high. The next depositor's share
amount, `assets * supply / totalAssets()`, then truncates toward zero.

### Attack

1. Attacker calls `deposit(1)`. Supply is zero, so the attacker receives exactly 1 share.
2. Attacker transfers 10,000 ether of the asset straight to the vault. No shares are
   minted; the single existing share is now worth ~10,000 ether.
3. Victim calls `deposit(20_000 ether)`. The share amount is
   `20_000e18 * 1 / (10_000e18 + 1) = 1` after truncation. The victim receives 1 share for
   a 20,000-ether deposit.
4. Attacker calls `redeem(1)`. The pool now holds ~30,000 ether across 2 shares, so the
   attacker's single share returns ~15,000 ether.

Net result: the attacker invested 10,000 ether and recovered ~15,000 ether. The 5,000
ether of profit comes straight out of the victim's deposit.

### Proof of concept

`test/MiniVault.poc.t.sol`, function `test_inflationAttack_stealsVictimDeposit`, run on
`master`:

```
attacker profit (wei): 4999999999999999999999
victim loss (wei):     4999999999999999999999
```

### Recommendation

Add virtual shares and a virtual asset (a decimals offset) to every conversion so a
direct donation cannot move the rate enough to round a depositor to dust:

```solidity
uint256 private constant OFFSET = 1e6;

function convertToShares(uint256 assets) public view returns (uint256) {
    return (assets * (totalShares + OFFSET)) / (totalAssets() + 1);
}

function convertToAssets(uint256 shares) public view returns (uint256) {
    return (shares * (totalAssets() + 1)) / (totalShares + OFFSET);
}
```

This is the mitigation used by OpenZeppelin's ERC-4626 implementation. On the `fixed`
branch, the same proof-of-concept shows the attacker losing ~5,000 ether on the attempt
and the victim recovering ~100% of the deposit (dust-level rounding aside).

### Severity

High. The impact is direct, unconditional theft of user funds. The only precondition is
ordering, which an attacker controls by front-running the first genuine deposit.

---

## Informational, Gas & Non-Critical

## I-01, Floating pragma (Informational)

`pragma solidity ^0.8.20;` (L2) leaves the compiler version unpinned. Pin an exact version for production so the deployed bytecode is reproducible.

## N-01, redeem lacks the zero-shares guard that deposit has (Non-Critical)

`deposit` rejects zero-share calls with `require(shares > 0)` (L57) but `redeem` (L71) has no symmetric check: `redeem(0)` proceeds, writes storage and emits an event for a no-op. Add `require(shares > 0)` to `redeem`.

## G-01, require strings cost more than custom errors (Gas)

The `ZERO_SHARES` / `TRANSFER_FROM_FAILED` / `TRANSFER_FAILED` reason strings (L57, L61, L77) cost more to deploy and revert with than custom errors. Replace them with `error` declarations and `revert`.

## Scope and disclaimer

`MiniVault` is intentionally vulnerable code written to demonstrate audit methodology end
to end. It is not production code and must never be deployed. The finding above is a real
vulnerability in this demo contract, reproduced with an executable proof-of-concept, not
an invented severity.
