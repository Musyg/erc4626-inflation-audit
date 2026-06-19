// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
}

/// @title  MiniVault (remediated)
/// @notice A minimal ERC-4626-style yield vault. Users deposit the underlying
///         `asset` and receive shares proportional to their contribution.
///         Shares are redeemable for the underlying at the current exchange rate.
/// @dev    Conversions add virtual shares (`OFFSET`) and one virtual asset to
///         every computation. The virtual amounts absorb any direct token
///         donation, so the first depositor can no longer move the exchange
///         rate to round a later depositor down to dust. This is the standard
///         mitigation for the ERC-4626 first-deposit inflation attack.
contract MiniVault {
    IERC20 public immutable asset;

    uint256 public totalShares;
    mapping(address => uint256) public balanceOf;

    /// @dev Virtual share count added to every conversion. Pairs with the
    ///      single virtual asset (the `+ 1` below) to bound the share price.
    uint256 private constant OFFSET = 1e6;

    event Deposit(address indexed caller, uint256 assets, uint256 shares);
    event Withdraw(address indexed caller, uint256 assets, uint256 shares);

    constructor(IERC20 _asset) {
        asset = _asset;
    }

    /// @notice Total underlying assets currently controlled by the vault.
    function totalAssets() public view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    /// @notice Convert an amount of assets into the equivalent number of shares.
    function convertToShares(uint256 assets) public view returns (uint256) {
        return (assets * (totalShares + OFFSET)) / (totalAssets() + 1);
    }

    /// @notice Convert an amount of shares into the equivalent assets.
    function convertToAssets(uint256 shares) public view returns (uint256) {
        return (shares * (totalAssets() + 1)) / (totalShares + OFFSET);
    }

    /// @notice Deposit `assets` of the underlying and mint shares to the caller.
    function deposit(uint256 assets) external returns (uint256 shares) {
        shares = convertToShares(assets);
        require(shares > 0, "ZERO_SHARES");

        require(
            asset.transferFrom(msg.sender, address(this), assets),
            "TRANSFER_FROM_FAILED"
        );

        totalShares += shares;
        balanceOf[msg.sender] += shares;

        emit Deposit(msg.sender, assets, shares);
    }

    /// @notice Burn `shares` from the caller and return the underlying assets.
    function redeem(uint256 shares) external returns (uint256 assets) {
        assets = convertToAssets(shares);

        balanceOf[msg.sender] -= shares;
        totalShares -= shares;

        require(asset.transfer(msg.sender, assets), "TRANSFER_FAILED");

        emit Withdraw(msg.sender, assets, shares);
    }
}
