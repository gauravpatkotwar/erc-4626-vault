// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/ERC4626Vault.sol";
import "../src/MockERC20.sol";
import "../src/MockYieldSource.sol";

contract ERC4626VaultTest is Test {
    ERC4626Vault vault;
    MockERC20 usdc;
    MockYieldSource yieldSource;

    address owner = address(0x1);
    address alice = address(0x2);
    address bob = address(0x3);

    uint256 USDC_DECIMALS = 6;
    uint256 USDC_SCALE = 10**6;

    function setUp() public {
        vm.prank(owner);
        usdc = new MockERC20("USDC", "USDC", 1_000_000 * USDC_SCALE);
        yieldSource = new MockYieldSource(address(this)); // placeholder
        vault = new ERC4626Vault("Vault USDC", "vUSDC", address(usdc), address(yieldSource));

        // Fund users
        usdc.transfer(alice, 100_000 * USDC_SCALE);
        usdc.transfer(bob, 100_000 * USDC_SCALE);
    }

    // ===== DEPOSIT / MINT =====

    function testDepositMintsShares() public {
        uint256 deposit = 1000 * USDC_SCALE;
        vm.prank(alice);
        usdc.approve(address(vault), deposit);
        vm.prank(alice);
        uint256 shares = vault.deposit(deposit, alice);

        // First depositor: 1:1 ratio
        assertEq(shares, deposit);
        assertEq(usdc.balanceOf(address(vault)), deposit);
        assertEq(vault.balanceOf(alice), shares);
    }

    function testDepositWithSlippage() public {
        // Alice deposits first
        uint256 aliceDeposit = 1000 * USDC_SCALE;
        vm.prank(alice);
        usdc.approve(address(vault), aliceDeposit);
        vm.prank(alice);
        vault.deposit(aliceDeposit, alice);

        // Bob deposits when vault has more assets -> different share ratio
        uint256 bobDeposit = 2000 * USDC_SCALE;
        vm.prank(bob);
        usdc.approve(address(vault), bobDeposit);
        vm.prank(bob);
        uint256 bobShares = vault.deposit(bobDeposit, bob);

        // With 3000 total assets and 3000 shares, 1:1 still (no yield yet)
        assertEq(bobShares, bobDeposit);
        assertEq(vault.totalSupply(), aliceDeposit + bobDeposit);
    }

    function testMintMintsShares() public {
        uint256 sharesToMint = 500 * USDC_SCALE;
        uint256 assetsNeeded = vault.previewMint(sharesToMint);

        vm.prank(alice);
        usdc.approve(address(vault), assetsNeeded);
        vm.prank(alice);
        uint256 assets = vault.mint(sharesToMint, alice);

        assertEq(assets, assetsNeeded);
        assertEq(vault.balanceOf(alice), sharesToMint);
        assertEq(usdc.balanceOf(address(vault)), assetsNeeded);
    }

    // ===== WITHDRAW / REDEEM =====

    function testWithdrawReturnsAssets() public {
        uint256 deposit = 1000 * USDC_SCALE;
        vm.prank(alice);
        usdc.approve(address(vault), deposit);
        vm.prank(alice);
        uint256 shares = vault.deposit(deposit, alice);

        uint256 withdraw = 500 * USDC_SCALE;
        vm.prank(alice);
        uint256 sharesBurned = vault.withdraw(withdraw, alice, alice);

        assertEq(sharesBurned, withdraw); // 1:1 ratio
        assertEq(usdc.balanceOf(alice), 100_000 * USDC_SCALE - deposit + withdraw);
        assertEq(vault.balanceOf(alice), shares - sharesBurned);
        assertEq(vault.totalAssets(), deposit - withdraw);
    }

    function testRedeemReturnsAssets() public {
        uint256 deposit = 1000 * USDC_SCALE;
        vm.prank(alice);
        usdc.approve(address(vault), deposit);
        vm.prank(alice);
        vault.deposit(deposit, alice);

        uint256 sharesToRedeem = 250 * USDC_SCALE;
        uint256 assetsExpected = vault.previewRedeem(sharesToRedeem);

        vm.prank(alice);
        uint256 assets = vault.redeem(sharesToRedeem, alice, alice);

        assertEq(assets, assetsExpected);
        assertEq(vault.balanceOf(alice), deposit - sharesToRedeem);
    }

    function testWithdrawMoreThanBalanceReverts() public {
        vm.prank(alice);
        usdc.approve(address(vault), 1000 * USDC_SCALE);
        vm.prank(alice);
        vault.deposit(1000 * USDC_SCALE, alice);

        vm.expectRevert("Insufficient shares");
        vm.prank(alice);
        vault.withdraw(2000 * USDC_SCALE, alice, alice);
    }

    // ===== YIELD =====

    function testYieldIncreasesShareValue() public {
        // Alice deposits 1000 USDC
        uint256 deposit = 1000 * USDC_SCALE;
        vm.prank(alice);
        usdc.approve(address(vault), deposit);
        vm.prank(alice);
        vault.deposit(deposit, alice);

        // Credit 100 USDC yield
        vm.prank(owner);
        yieldSource.creditYield(100 * USDC_SCALE);

        // Harvest - this increases totalAssets but not totalSupply
        vm.prank(owner);
        vault.harvest();

        // Alice's 1000 shares should now be worth more than 1000 USDC
        uint256 aliceAssets = vault.convertToAssets(vault.balanceOf(alice));
        assertGt(aliceAssets, deposit);

        // Bob deposits after yield - gets fewer shares per USDC
        uint256 bobDeposit = 1000 * USDC_SCALE;
        vm.prank(bob);
        usdc.approve(address(vault), bobDeposit);
        vm.prank(bob);
        uint256 bobShares = vault.deposit(bobDeposit, bob);

        assertLt(bobShares, bobDeposit); // shares worth more than 1 USDC each
    }

    function testHarvestTakesFee() public {
        uint256 deposit = 1000 * USDC_SCALE;
        vm.prank(alice);
        usdc.approve(address(vault), deposit);
        vm.prank(alice);
        vault.deposit(deposit, alice);

        // Credit 1000 USDC yield, 10% fee = 100 USDC to owner
        vm.prank(owner);
        yieldSource.creditYield(1000 * USDC_SCALE);
        vm.prank(owner);
        vault.harvest();

        uint256 ownerShares = vault.balanceOf(owner);
        assertGt(ownerShares, 0); // owner received fee shares

        // Total shares now include fee shares
        assertGt(vault.totalSupply(), deposit);
    }

    function testHarvestOnlyOwner() public {
        vm.expectRevert("Ownable: caller is not the owner");
        vm.prank(alice);
        vault.harvest();
    }

    // ===== PREVIEW / MAX =====

    function testPreviewDeposit() public {
        uint256 assets = 500 * USDC_SCALE;
        uint256 shares = vault.previewDeposit(assets);
        assertEq(shares, assets); // 1:1 initially
    }

    function testPreviewWithdraw() public {
        uint256 deposit = 1000 * USDC_SCALE;
        vm.prank(alice);
        usdc.approve(address(vault), deposit);
        vm.prank(alice);
        vault.deposit(deposit, alice);

        uint256 shares = vault.previewWithdraw(500 * USDC_SCALE);
        assertEq(shares, 500 * USDC_SCALE);
    }

    function testMaxWithdraw() public {
        vm.prank(alice);
        usdc.approve(address(vault), 1000 * USDC_SCALE);
        vm.prank(alice);
        vault.deposit(1000 * USDC_SCALE, alice);

        uint256 max = vault.maxWithdraw(alice);
        assertEq(max, vault.totalAssets());
    }

    function testMaxRedeem() public {
        vm.prank(alice);
        usdc.approve(address(vault), 1000 * USDC_SCALE);
        vm.prank(alice);
        vault.deposit(1000 * USDC_SCALE, alice);

        uint256 max = vault.maxRedeem(alice);
        assertEq(max, vault.balanceOf(alice));
    }

    // ===== DECIMALS =====

    function testDecimalsMatchAsset() public {
        assertEq(vault.decimals(), usdc.decimals());
    }

    // ===== FUZZ TESTS =====

    function testFuzzDepositWithdraw(uint256 amount) public {
        vm.assume(amount > 0 && amount <= 10000 * USDC_SCALE);

        vm.prank(alice);
        usdc.approve(address(vault), amount);
        vm.prank(alice);
        uint256 shares = vault.deposit(amount, alice);

        vm.prank(alice);
        vault.withdraw(shares, alice, alice); // withdraw by shares amount

        assertEq(vault.balanceOf(alice), 0);
        assertEq(usdc.balanceOf(alice), 100_000 * USDC_SCALE); // back to original
    }

    function testFuzzDepositRedeem(uint256 amount) public {
        vm.assume(amount > 0 && amount <= 10000 * USDC_SCALE);

        vm.prank(alice);
        usdc.approve(address(vault), amount);
        vm.prank(alice);
        uint256 shares = vault.deposit(amount, alice);

        vm.prank(alice);
        vault.redeem(shares, alice, alice);

        assertEq(vault.balanceOf(alice), 0);
        assertEq(usdc.balanceOf(alice), 100_000 * USDC_SCALE);
    }

    function testFuzzYieldProRata(uint256 aliceAmt, uint256 bobAmt, uint256 yieldAmt) public {
        vm.assume(aliceAmt > 0 && aliceAmt <= 50000 * USDC_SCALE);
        vm.assume(bobAmt > 0 && bobAmt <= 50000 * USDC_SCALE);
        vm.assume(yieldAmt > 0 && yieldAmt <= 10000 * USDC_SCALE);

        // Both deposit
        vm.prank(alice);
        usdc.approve(address(vault), aliceAmt);
        vm.prank(alice);
        uint256 aliceShares = vault.deposit(aliceAmt, alice);

        vm.prank(bob);
        usdc.approve(address(vault), bobAmt);
        vm.prank(bob);
        uint256 bobShares = vault.deposit(bobAmt, bob);

        // Credit yield and harvest
        vm.prank(owner);
        yieldSource.creditYield(yieldAmt);
        vm.prank(owner);
        vault.harvest();

        // Both should see their shares increase in value proportionally
        uint256 aliceValue = vault.convertToAssets(aliceShares);
        uint256 bobValue = vault.convertToAssets(bobShares);

        // Ratio of values should match ratio of deposits
        assertEq(
            (aliceValue * bobAmt) / aliceAmt,
            (bobValue * aliceAmt) / bobAmt
        );
    }

    // ===== INVARIANT =====

    invariant totalSupplyGTZeroWhenAssetsExist() {
        if (vault.totalAssets() > 0) {
            assertGt(vault.totalSupply(), 0);
        }
    }

    invariant sharesNeverExceedAssets() {
        // totalSupply shares should never be worth more than totalAssets
        uint256 sharesValue = vault.convertToAssets(vault.totalSupply());
        assertLe(sharesValue, vault.totalAssets() + 1); // +1 for rounding
    }
}