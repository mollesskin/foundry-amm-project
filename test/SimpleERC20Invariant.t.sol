// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/SimpleERC20.sol";
import "./SimpleERC20Handler.t.sol";

contract SimpleERC20InvariantTest is Test {
    SimpleERC20 public token;
    SimpleERC20Handler public handler;
    address public owner = address(0x123);
    uint256 public constant INITIAL_SUPPLY = 1_000_000 * 1e18;

    function setUp() public {
        vm.prank(owner);
        token = new SimpleERC20("Test Token", "TEST", INITIAL_SUPPLY);
        
        handler = new SimpleERC20Handler(token);
        
        targetContract(address(handler));
        
        bytes4[] memory selectors = new bytes4[](5);
        selectors[0] = SimpleERC20Handler.mint.selector;
        selectors[1] = SimpleERC20Handler.burn.selector;
        selectors[2] = SimpleERC20Handler.transfer.selector;
        selectors[3] = SimpleERC20Handler.approve.selector;
        selectors[4] = SimpleERC20Handler.transferFrom.selector;
        
        targetSelector(FuzzSelector({
            addr: address(handler),
            selectors: selectors
        }));
    }

    function invariant_totalSupplyEqualsSumOfBalances() public view {
        uint256 sumBalances = 0;
        
        address[] memory users = handler.getUsers();
        for (uint256 i = 0; i < users.length; i++) {
            sumBalances += token.balanceOf(users[i]);
        }
        
        sumBalances += token.balanceOf(owner);
       
        sumBalances += token.balanceOf(address(token));
        sumBalances += token.balanceOf(address(handler));
        
        assertEq(token.totalSupply(), sumBalances, "Total supply does not equal sum of all balances");
    }

    function invariant_noAddressExceedsTotalSupply() public view {
        uint256 totalSupply = token.totalSupply();
        
        address[] memory users = handler.getUsers();
        for (uint256 i = 0; i < users.length; i++) {
            assertLe(token.balanceOf(users[i]), totalSupply, "User balance exceeds total supply");
        }
        
        assertLe(token.balanceOf(owner), totalSupply, "Owner balance exceeds total supply");
    }

    function invariant_conservationOfTokens() public view {
        uint256 netGhostSupply = handler.ghost_totalMinted() - handler.ghost_totalBurned();
        uint256 actualSupply = token.totalSupply() - INITIAL_SUPPLY;
        
        assertEq(netGhostSupply, actualSupply, "Token conservation violated");
    }

    function invariant_netBalanceMatchesSupply() public view {
        uint256 sumGhostBalances = 0;
        
        address[] memory users = handler.getUsers();
        for (uint256 i = 0; i < users.length; i++) {
            sumGhostBalances += handler.ghost_netBalance(users[i]);
        }
        
        uint256 ownerActualBalance = token.balanceOf(owner);
        uint256 initialOwnerBalance = INITIAL_SUPPLY;
        
        assertEq(
            token.totalSupply(),
            initialOwnerBalance + sumGhostBalances,
            "Ghost balances don't match total supply"
        );
    }

    function invariant_callSummary() public view {
        handler.callSummary();
    }
}
