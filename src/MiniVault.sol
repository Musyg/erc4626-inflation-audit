// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
}

/// @title  MiniVault
/// @notice A minimal ERC-4626-style yield vault. Users deposit the underlying
///         `asset` and receive shares proportional to their contribution.
///         Shares are redeemable for the underlying at the current exchange rate.
/// @dev    The exchange rate is derived from the live asset balance held by the
///         vault (`totalAssets`). Shares track each depositor's claim on that pool.
contract MiniVault {
    IERC20 public immutable asset;

    uint256 public totalShares;
    mapping(address => uint256) public balanceOf;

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
        uint256 supply = totalShares;
        if (supply == 0) {
            return assets;
        }
        return (assets * supply) / totalAssets();
    }

    /// @notice Convert an amount of shares into the equivalent assets.
    function convertToAssets(uint256 shares) public view returns (uint256) {
        uint256 supply = totalShares;
        if (supply == 0) {
            return shares;
        }
        return (shares * totalAssets()) / supply;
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
