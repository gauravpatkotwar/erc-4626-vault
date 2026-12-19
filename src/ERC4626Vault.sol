// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title ERC4626Vault
 * @dev ERC-4626 Tokenized Vault. Users deposit an underlying ERC20 asset and
 * receive vault shares representing their pro-rata claim on the vault's assets
 * plus any accumulated yield.
 *
 * Yield is harvested by calling `harvest()`, which mints additional shares
 * to the protocol (fee) and/or distributes them pro-rata to existing shares.
 */
contract ERC4626Vault is ERC20, ReentrancyGuard, Ownable {
    IERC20 public immutable assetToken;
    address public immutable yieldSource;

    // Total underlying assets managed by the vault (excludes shares issued for fees)
    uint256 public totalAssetsManaged;

    // Yield fee: basis points taken on harvested yield (e.g. 1000 = 10%)
    uint16 public constant YIELD_FEE_BPS = 1000;

    event Deposit(address indexed sender, address indexed owner, uint256 assets, uint256 shares);
    event Withdraw(address indexed sender, address indexed receiver, address indexed owner, uint256 assets, uint256 shares);
    event Harvest(uint256 yieldAssets, uint256 feeAssets, uint256 totalAssets);

    constructor(
        string memory name,
        string memory symbol,
        address _assetToken,
        address _yieldSource
    ) ERC20(name, symbol) Ownable(msg.sender) {
        assetToken = IERC20(_assetToken);
        yieldSource = _yieldSource;
    }

    // ===== ERC-4626 CORE =====

    function asset() public view returns (IERC20) {
        return assetToken;
    }

    function totalAssets() public view virtual returns (uint256) {
        // total underlying = asset balance + managed assets not yet in token balance
        return assetToken.balanceOf(address(this)) + totalAssetsManaged;
    }

    function convertToShares(uint256 assets) public view virtual returns (uint256 shares) {
        return _convertToShares(assets);
    }

    function convertToAssets(uint256 shares) public view virtual returns (uint256 assets) {
        return _convertToAssets(shares);
    }

    function maxDeposit(address receiver) public view virtual returns (uint256 maxAssets) {
        return type(uint256).max;
    }

    function previewDeposit(uint256 assets) public view virtual returns (uint256 shares) {
        return _convertToShares(assets);
    }

    function deposit(uint256 assets, address receiver) public nonReentrant returns (uint256 shares) {
        require(assets > 0, "Zero deposit");
        require(assets <= maxDeposit(receiver), "Exceeds max deposit");

        IERC20(asset).safeTransferFrom(msg.sender, address(this), assets);

        uint256 sharesIssued = _convertToShares(assets);
        _mint(receiver, sharesIssued);
        totalAssetsManaged += assets;

        emit Deposit(msg.sender, receiver, assets, sharesIssued);
        return sharesIssued;
    }

    function maxMint(address receiver) public view virtual returns (uint256 maxShares) {
        return type(uint256).max;
    }

    function previewMint(uint256 shares) public view virtual returns (uint256 assets) {
        return _convertToAssets(shares);
    }

    function mint(uint256 shares, address receiver) public nonReentrant returns (uint256 assets) {
        require(shares > 0, "Zero mint");
        require(shares <= maxMint(receiver), "Exceeds max mint");

        assets = _convertToAssets(shares);
        require(assets > 0, "Zero assets");

        IERC20(asset).safeTransferFrom(msg.sender, address(this), assets);

        totalAssetsManaged += assets;
        _mint(receiver, shares);

        emit Deposit(msg.sender, receiver, assets, shares);
        return assets;
    }

    function maxWithdraw(address owner) public view virtual returns (uint256 maxAssets) {
        return totalAssets();
    }

    function previewWithdraw(uint256 assets) public view virtual returns (uint256 shares) {
        return _convertToShares(assets);
    }

    function withdraw(uint256 assets, address receiver, address owner) public nonReentrant returns (uint256 shares) {
        require(assets > 0, "Zero withdraw");
        require(assets <= maxWithdraw(owner), "Exceeds max withdraw");

        shares = _convertToShares(assets);
        require(shares > 0, "Zero shares");
        require(shares <= balanceOf(owner), "Insufficient shares");

        totalAssetsManaged = totalAssetsManaged >= assets ? totalAssetsManaged - assets : 0;

        _burn(owner, shares);
        IERC20(asset).safeTransfer(receiver, assets);

        emit Withdraw(msg.sender, receiver, owner, assets, shares);
        return shares;
    }

    function maxRedeem(address owner) public view virtual returns (uint256 maxShares) {
        return balanceOf(owner);
    }

    function previewRedeem(uint256 shares) public view virtual returns (uint256 assets) {
        return _convertToAssets(shares);
    }

    function redeem(uint256 shares, address receiver, address owner) public nonReentrant returns (uint256 assets) {
        require(shares > 0, "Zero redeem");
        require(shares <= maxRedeem(owner), "Exceeds max redeem");

        assets = _convertToAssets(shares);
        require(assets > 0, "Zero assets");
        require(assets <= totalAssets(), "Insufficient assets");

        totalAssetsManaged = totalAssetsManaged >= assets ? totalAssetsManaged - assets : 0;

        _burn(owner, shares);
        IERC20(asset).safeTransfer(receiver, assets);

        emit Withdraw(msg.sender, receiver, owner, assets, shares);
        return assets;
    }

    // ===== YIELD =====

    /**
     * @dev Harvest yield from the yield source. Mints fee shares to owner,
     * distributes remaining yield pro-rata to all share holders by increasing
     * the effective asset-per-share ratio.
     */
    function harvest() public nonReentrant onlyOwner {
        uint256 assetsBefore = totalAssets();

        // In a real vault, yieldSource would be a strategy that returns yield
        // Here we simulate yield by crediting totalAssetsManaged
        // (yieldSource can be a contract that implements harvestYield())
        if (yieldSource != address(0)) {
            // Attempt to call yield source; ignore if not implemented
            (bool success, bytes memory data) = yieldSource.call(
                abi.encodeWithSelector(bytes4(keccak256("harvestYield()")))
            );
            if (success && data.length == 32) {
                uint256 yieldAssets = abi.decode(data, (uint256));
                totalAssetsManaged += yieldAssets;
            }
        }

        uint256 assetsAfter = totalAssets();
        uint256 yieldAssets = assetsAfter - assetsBefore;
        uint256 feeAssets = (yieldAssets * YIELD_FEE_BPS) / 10000;

        if (feeAssets > 0) {
            uint256 feeShares = _convertToShares(feeAssets);
            _mint(owner(), feeShares);
        }

        emit Harvest(yieldAssets, feeAssets, assetsAfter);
    }

    // ===== INTERNAL CONVERSION =====

    function _convertToShares(uint256 assets) internal view returns (uint256 shares) {
        if (totalSupply() == 0) {
            return assets;
        }
        return (assets * totalSupply()) / totalAssets();
    }

    function _convertToAssets(uint256 shares) internal view returns (uint256 assets) {
        if (totalSupply() == 0) {
            return shares;
        }
        return (shares * totalAssets()) / totalSupply();
    }

    // ===== ERC20 OVERRIDES =====

    function decimals() public view override returns (uint8) {
        return assetToken.decimals();
    }

    function name() public view override returns (string memory) {
        return super.name();
    }

    function symbol() public view override returns (string memory) {
        return super.symbol();
    }
}