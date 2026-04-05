// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/AMM.sol";
import "../src/TokenA.sol";
import "../src/TokenB.sol";
import "../src/LPToken.sol";

contract AMMTest is Test {
    TokenA internal tokenA;
    TokenB internal tokenB;
    AMM internal amm;
    LPToken internal lpToken;

    address internal owner = address(0x123);
    address internal alice = address(0x456);
    address internal bob = address(0x789);

    uint256 internal constant INITIAL_SUPPLY = 10_000_000e18;
    uint256 internal constant INITIAL_A = 1_000e18;
    uint256 internal constant INITIAL_B = 2_000e18;

    function setUp() public {
        vm.startPrank(owner);
        tokenA = new TokenA(INITIAL_SUPPLY);
        tokenB = new TokenB(INITIAL_SUPPLY);
        amm = new AMM(address(tokenA), address(tokenB));
        lpToken = amm.lpToken();

        tokenA.transfer(alice, 1_000_000e18);
        tokenB.transfer(alice, 1_000_000e18);
        tokenA.transfer(bob, 1_000_000e18);
        tokenB.transfer(bob, 1_000_000e18);

        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(alice);
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(bob);
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        vm.stopPrank();
    }

    function _seedPool() internal {
        vm.prank(owner);
        amm.addLiquidity(INITIAL_A, INITIAL_B);
    }

    function test_AddLiquidity_FirstProvider() public {
        vm.prank(owner);
        uint256 liquidity = amm.addLiquidity(INITIAL_A, INITIAL_B);

        assertEq(liquidity, _sqrt(INITIAL_A * INITIAL_B));
        assertEq(lpToken.balanceOf(owner), liquidity);
        assertEq(tokenA.balanceOf(address(amm)), INITIAL_A);
        assertEq(tokenB.balanceOf(address(amm)), INITIAL_B);
    }

    function test_AddLiquidity_SubsequentProvider() public {
        _seedPool();

        vm.prank(alice);
        uint256 liquidity = amm.addLiquidity(500e18, 1_000e18);

        assertEq(liquidity, lpToken.balanceOf(owner) / 2);
        assertEq(lpToken.balanceOf(alice), liquidity);
        assertEq(tokenA.balanceOf(address(amm)), 1_500e18);
        assertEq(tokenB.balanceOf(address(amm)), 3_000e18);
    }

    function test_AddLiquidity_RevertOnZeroAmounts() public {
        vm.prank(owner);
        vm.expectRevert("AMM: zero amount");
        amm.addLiquidity(0, INITIAL_B);
    }

    function test_AddLiquidity_RevertOnSingleSidedRatio() public {
        _seedPool();

        vm.prank(alice);
        vm.expectRevert("AMM: non-proportional liquidity");
        amm.addLiquidity(500e18, 500e18);
    }

    function test_RemoveLiquidity_Partial() public {
        _seedPool();
        uint256 halfLiquidity = lpToken.balanceOf(owner) / 2;

        vm.prank(owner);
        (uint256 amountA, uint256 amountB) = amm.removeLiquidity(halfLiquidity);

        assertApproxEqAbs(amountA, INITIAL_A / 2, 1);
        assertApproxEqAbs(amountB, INITIAL_B / 2, 1);
        assertApproxEqAbs(tokenA.balanceOf(address(amm)), INITIAL_A / 2, 1);
        assertApproxEqAbs(tokenB.balanceOf(address(amm)), INITIAL_B / 2, 1);
    }

    function test_RemoveLiquidity_Full() public {
        _seedPool();
        uint256 liquidity = lpToken.balanceOf(owner);

        vm.prank(owner);
        amm.removeLiquidity(liquidity);

        assertEq(lpToken.totalSupply(), 0);
        assertEq(tokenA.balanceOf(address(amm)), 0);
        assertEq(tokenB.balanceOf(address(amm)), 0);
    }

    function test_RemoveLiquidity_RevertOnZero() public {
        _seedPool();

        vm.prank(owner);
        vm.expectRevert("AMM: zero liquidity burn");
        amm.removeLiquidity(0);
    }

    function test_SwapTokenAToTokenB() public {
        _seedPool();

        uint256 amountIn = 100e18;
        uint256 expectedOut = amm.getAmountOut(amountIn, INITIAL_A, INITIAL_B);
        uint256 aliceBefore = tokenB.balanceOf(alice);

        vm.prank(alice);
        uint256 amountOut = amm.swap(address(tokenA), amountIn, expectedOut);

        assertEq(amountOut, expectedOut);
        assertEq(tokenB.balanceOf(alice), aliceBefore + amountOut);
        assertEq(tokenA.balanceOf(address(amm)), INITIAL_A + amountIn);
    }

    function test_SwapTokenBToTokenA() public {
        _seedPool();

        uint256 amountIn = 100e18;
        uint256 expectedOut = amm.getAmountOut(amountIn, INITIAL_B, INITIAL_A);
        uint256 aliceBefore = tokenA.balanceOf(alice);

        vm.prank(alice);
        uint256 amountOut = amm.swap(address(tokenB), amountIn, expectedOut);

        assertEq(amountOut, expectedOut);
        assertEq(tokenA.balanceOf(alice), aliceBefore + amountOut);
        assertEq(tokenB.balanceOf(address(amm)), INITIAL_B + amountIn);
    }

    function test_Swap_RevertOnSlippageProtection() public {
        _seedPool();

        vm.prank(alice);
        vm.expectRevert("AMM: slippage exceeded");
        amm.swap(address(tokenA), 100e18, 1_000e18);
    }

    function test_Swap_RevertOnZeroAmount() public {
        _seedPool();

        vm.prank(alice);
        vm.expectRevert("AMM: zero swap amount");
        amm.swap(address(tokenA), 0, 0);
    }

    function test_Swap_RevertOnInvalidToken() public {
        _seedPool();

        vm.prank(alice);
        vm.expectRevert("AMM: invalid tokenIn");
        amm.swap(address(0xdead), 100e18, 1);
    }

    function test_Swap_LargeTradeHasHighPriceImpact() public {
        _seedPool();

        uint256 smallOut = amm.getAmountOut(10e18, INITIAL_A, INITIAL_B);
        uint256 largeOut = amm.getAmountOut(500e18, INITIAL_A, INITIAL_B);

        assertLt(largeOut / 500, smallOut / 10);
    }

    function test_KInvariant_NonDecreasingAfterSwap() public {
        _seedPool();
        uint256 kBefore = tokenA.balanceOf(address(amm)) * tokenB.balanceOf(address(amm));

        vm.prank(alice);
        amm.swap(address(tokenA), 100e18, 1);

        uint256 kAfter = tokenA.balanceOf(address(amm)) * tokenB.balanceOf(address(amm));
        assertGe(kAfter, kBefore);
    }

    function test_GetAmountOut_RevertOnBadReserves() public {
        vm.expectRevert("AMM: bad reserves");
        amm.getAmountOut(100e18, 0, 1_000e18);
    }

    function test_GetReserves_UpdatesAfterLiquidityAndSwap() public {
        _seedPool();
        (uint256 reserveA, uint256 reserveB) = amm.getReserves();
        assertEq(reserveA, INITIAL_A);
        assertEq(reserveB, INITIAL_B);

        vm.prank(alice);
        amm.swap(address(tokenA), 100e18, 1);

        (reserveA, reserveB) = amm.getReserves();
        assertEq(reserveA, tokenA.balanceOf(address(amm)));
        assertEq(reserveB, tokenB.balanceOf(address(amm)));
    }

    function testFuzz_SwapPreservesPositiveReserves(uint96 rawAmountIn) public {
        _seedPool();

        uint256 amountIn = bound(uint256(rawAmountIn), 1e6, 200e18);
        uint256 reserveABefore = tokenA.balanceOf(address(amm));
        uint256 reserveBBefore = tokenB.balanceOf(address(amm));

        vm.prank(alice);
        uint256 amountOut = amm.swap(address(tokenA), amountIn, 1);

        assertGt(amountOut, 0);
        assertEq(tokenA.balanceOf(address(amm)), reserveABefore + amountIn);
        assertLt(tokenB.balanceOf(address(amm)), reserveBBefore);
        assertGt(tokenB.balanceOf(address(amm)), 0);
    }

    function _sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y == 0) return 0;
        if (y <= 3) return 1;

        z = y;
        uint256 x = y / 2 + 1;
        while (x < z) {
            z = x;
            x = (y / x + x) / 2;
        }
    }
}
