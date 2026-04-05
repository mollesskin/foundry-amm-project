// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

interface IERC20Like {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
}

interface IUniswapV2Router02 {
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
}

contract ForkMainnetTest is Test {
    address internal constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address internal constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address internal constant UNISWAP_V2_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;

    function _forkMainnetOrSkip() internal returns (bool) {
        string memory rpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpcUrl).length == 0) {
            emit log("MAINNET_RPC_URL is not set; skipping fork test.");
            return false;
        }

        vm.createSelectFork(rpcUrl);
        return true;
    }

    function testFork_ReadUSDCTotalSupply() public {
        if (!_forkMainnetOrSkip()) return;

        uint256 totalSupply = IERC20Like(USDC).totalSupply();

        assertGt(totalSupply, 1_000_000_000 * 1e6, "USDC supply should be non-trivial on mainnet");
    }

    function testFork_UniswapV2Swap_DAIToUSDC() public {
        if (!_forkMainnetOrSkip()) return;

        address trader = makeAddr("forkTrader");
        uint256 amountIn = 1_000e18;

        deal(DAI, trader, amountIn);

        vm.startPrank(trader);
        IERC20Like(DAI).approve(UNISWAP_V2_ROUTER, amountIn);

        address[] memory path = new address[](2);
        path[0] = DAI;
        path[1] = USDC;

        uint256 usdcBefore = IERC20Like(USDC).balanceOf(trader);
        uint256[] memory amounts = IUniswapV2Router02(UNISWAP_V2_ROUTER).swapExactTokensForTokens(
            amountIn,
            1,
            path,
            trader,
            block.timestamp + 1 hours
        );
        uint256 usdcAfter = IERC20Like(USDC).balanceOf(trader);
        vm.stopPrank();

        assertEq(amounts.length, 2, "router should return path amounts");
        assertEq(amounts[0], amountIn, "router input mismatch");
        assertGt(amounts[1], 0, "router output should be positive");
        assertGt(usdcAfter, usdcBefore, "trader should receive USDC");

        uint256 currentBlock = block.number;
        vm.rollFork(currentBlock);
        assertEq(block.number, currentBlock, "fork should remain on the selected block");
    }
}
