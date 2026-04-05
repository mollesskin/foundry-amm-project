// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/LendingPool.sol";
import "../src/MockPriceOracle.sol";
import "../src/TokenA.sol";
import "../src/TokenB.sol";

contract LendingPoolTest is Test {
    TokenA internal collateral;
    TokenB internal debt;
    MockPriceOracle internal oracle;
    LendingPool internal pool;

    address internal owner = address(0x123);
    address internal alice = address(0x456);
    address internal bob = address(0x789);

    uint256 internal constant INITIAL_SUPPLY = 10_000_000e18;
    uint256 internal constant ANNUAL_INTEREST_BPS = 500;

    function setUp() public {
        vm.startPrank(owner);
        collateral = new TokenA(INITIAL_SUPPLY);
        debt = new TokenB(INITIAL_SUPPLY);
        oracle = new MockPriceOracle();
        pool = new LendingPool(address(collateral), address(debt), address(oracle), ANNUAL_INTEREST_BPS);

        oracle.setPrice(address(collateral), 2e18);
        oracle.setPrice(address(debt), 1e18);

        collateral.transfer(alice, 100_000e18);
        debt.transfer(alice, 100_000e18);
        debt.transfer(bob, 100_000e18);

        debt.mint(address(pool), 1_000_000e18);
        vm.stopPrank();

        vm.startPrank(alice);
        collateral.approve(address(pool), type(uint256).max);
        debt.approve(address(pool), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(bob);
        debt.approve(address(pool), type(uint256).max);
        vm.stopPrank();
    }

    function _depositCollateral() internal {
        vm.prank(alice);
        pool.deposit(1_000e18);
    }

    function test_DepositFlow() public {
        _depositCollateral();
        (uint256 deposited,,) = pool.getUserPosition(alice);
        assertEq(deposited, 1_000e18);
        assertEq(collateral.balanceOf(address(pool)), 1_000e18);
    }

    function test_WithdrawFlow() public {
        _depositCollateral();

        vm.prank(alice);
        pool.withdraw(400e18);

        (uint256 deposited,,) = pool.getUserPosition(alice);
        assertEq(deposited, 600e18);
    }

    function test_BorrowWithinLTV() public {
        _depositCollateral();

        vm.prank(alice);
        pool.borrow(1_500e18);

        (, uint256 borrowed, uint256 hf) = pool.getUserPosition(alice);
        assertEq(borrowed, 1_500e18);
        assertEq(hf, 1e18);
    }

    function test_BorrowExceedingLTVReverts() public {
        _depositCollateral();

        vm.prank(alice);
        vm.expectRevert("LendingPool: exceeds max LTV");
        pool.borrow(1_501e18);
    }

    function test_RepayPartial() public {
        _depositCollateral();

        vm.startPrank(alice);
        pool.borrow(1_000e18);
        pool.repay(400e18);
        vm.stopPrank();

        (, uint256 borrowed,) = pool.getUserPosition(alice);
        assertEq(borrowed, 600e18);
    }

    function test_RepayFull() public {
        _depositCollateral();

        vm.startPrank(alice);
        pool.borrow(1_000e18);
        pool.repay(type(uint256).max);
        vm.stopPrank();

        (, uint256 borrowed, uint256 hf) = pool.getUserPosition(alice);
        assertEq(borrowed, 0);
        assertEq(hf, type(uint256).max);
    }

    function test_InterestAccrualOverTime() public {
        _depositCollateral();

        vm.prank(alice);
        pool.borrow(1_000e18);

        vm.warp(block.timestamp + 365 days);
        uint256 debtAfterYear = pool.previewDebt(alice);

        assertApproxEqAbs(debtAfterYear, 1_050e18, 1e12);
    }

    function test_BorrowWithoutCollateralReverts() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: no collateral");
        pool.borrow(1e18);
    }

    function test_WithdrawWhileDebtMakesPositionUnsafeReverts() public {
        _depositCollateral();

        vm.startPrank(alice);
        pool.borrow(1_400e18);
        vm.expectRevert("LendingPool: unhealthy position");
        pool.withdraw(100e18);
        vm.stopPrank();
    }

    function test_LiquidationAfterPriceDrop() public {
        _depositCollateral();

        vm.prank(alice);
        pool.borrow(1_400e18);

        oracle.setPrice(address(collateral), 1e18);

        uint256 bobCollateralBefore = collateral.balanceOf(bob);

        vm.prank(bob);
        uint256 seized = pool.liquidate(alice, 700e18);

        assertGt(seized, 0);
        assertEq(collateral.balanceOf(bob), bobCollateralBefore + seized);
        (, uint256 borrowed, uint256 hf) = pool.getUserPosition(alice);
        assertLt(borrowed, 1_400e18);
        assertGt(hf, 0);
    }

    function test_LiquidationHealthyPositionReverts() public {
        _depositCollateral();

        vm.prank(alice);
        pool.borrow(500e18);

        vm.prank(bob);
        vm.expectRevert("LendingPool: position healthy");
        pool.liquidate(alice, 100e18);
    }

    function test_GetUserPositionReturnsState() public {
        _depositCollateral();

        vm.prank(alice);
        pool.borrow(1_000e18);

        (uint256 deposited, uint256 borrowed, uint256 hf) = pool.getUserPosition(alice);
        assertEq(deposited, 1_000e18);
        assertEq(borrowed, 1_000e18);
        assertGt(hf, 1e18);
    }
}
