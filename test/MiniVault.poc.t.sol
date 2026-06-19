// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {MiniVault, IERC20} from "../src/MiniVault.sol";

/// @dev Minimal ERC20 used as the vault's underlying asset for the PoC.
contract MockERC20 {
    string public name = "Mock Token";
    string public symbol = "MOCK";
    uint8 public decimals = 18;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

/// @notice Same inflation scenario as the `master` branch, run against the
///         remediated vault. The attack is now neutralised: the attacker loses
///         money attempting it and the victim recovers their full deposit.
contract MiniVaultInflationPoC is Test {
    MockERC20 internal token;
    MiniVault internal vault;

    address internal attacker = makeAddr("attacker");
    address internal victim = makeAddr("victim");

    uint256 internal constant DONATION = 10_000 ether;
    uint256 internal constant VICTIM_DEPOSIT = 20_000 ether;

    function setUp() public {
        token = new MockERC20();
        vault = new MiniVault(IERC20(address(token)));

        token.mint(attacker, DONATION + 1);
        token.mint(victim, VICTIM_DEPOSIT);
    }

    function test_inflationAttack_isNeutralized() public {
        // 1. Attacker seeds the empty vault with 1 wei.
        vm.startPrank(attacker);
        token.approve(address(vault), type(uint256).max);
        vault.deposit(1);

        // 2. Attacker donates assets directly, attempting to inflate the rate.
        token.transfer(address(vault), DONATION);
        vm.stopPrank();

        // 3. Victim deposits at the (now bounded) exchange rate.
        vm.startPrank(victim);
        token.approve(address(vault), type(uint256).max);
        uint256 victimShares = vault.deposit(VICTIM_DEPOSIT);
        vm.stopPrank();

        // The victim receives a meaningful, proportional share balance, not dust.
        assertGt(victimShares, 1, "victim is no longer rounded down to a single share");

        // 4. Attacker redeems and finds the attack unprofitable.
        uint256 attackerShares = vault.balanceOf(attacker);
        vm.prank(attacker);
        uint256 attackerOut = vault.redeem(attackerShares);

        uint256 attackerInvested = DONATION + 1;
        assertLt(attackerOut, attackerInvested, "attacker loses money attempting the attack");
        console2.log("attacker net (wei):", attackerInvested - attackerOut, "lost");

        // 5. Victim redeems and recovers essentially their full deposit.
        vm.prank(victim);
        uint256 victimOut = vault.redeem(victimShares);
        assertApproxEqRel(victimOut, VICTIM_DEPOSIT, 0.01e18, "victim recovers ~100% of deposit");
        console2.log("victim recovered (wei):", victimOut);
    }
}
