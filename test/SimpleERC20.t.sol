// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/SimpleERC20.sol";

contract SimpleERC20Test is Test {
    SimpleERC20 public token;
    address public owner = address(0x123);
    address public alice = address(0x456);
    address public bob = address(0x789);
    uint256 public constant INITIAL_SUPPLY = 1_000_000 * 1e18;

    function setUp() public {
        vm.prank(owner);
        token = new SimpleERC20("Test Token", "TEST", INITIAL_SUPPLY);
    }

    function test_InitialSupply() public view {
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.balanceOf(owner), INITIAL_SUPPLY);
        assertEq(token.balanceOf(alice), 0);
    }

    function test_Transfer() public {
        uint256 transferAmount = 1000 * 1e18;
        
        vm.prank(owner);
        token.transfer(alice, transferAmount);
        
        assertEq(token.balanceOf(owner), INITIAL_SUPPLY - transferAmount);
        assertEq(token.balanceOf(alice), transferAmount);
    }

    function test_TransferInsufficientBalance() public {
        uint256 transferAmount = INITIAL_SUPPLY + 1;
        
        vm.prank(alice);
        vm.expectRevert("ERC20: insufficient balance");
        token.transfer(bob, transferAmount);
    }

    function test_TransferToZeroAddress() public {
        vm.prank(owner);
        vm.expectRevert("ERC20: transfer to zero address");
        token.transfer(address(0), 100);
    }

    function test_Approve() public {
        uint256 approveAmount = 5000 * 1e18;
        
        vm.prank(owner);
        token.approve(alice, approveAmount);
        
        assertEq(token.allowance(owner, alice), approveAmount);
    }

    function test_TransferFrom() public {
        uint256 approveAmount = 5000 * 1e18;
        uint256 transferAmount = 3000 * 1e18;
        
        vm.prank(owner);
        token.approve(alice, approveAmount);
        
        vm.prank(alice);
        token.transferFrom(owner, bob, transferAmount);
        
        assertEq(token.balanceOf(owner), INITIAL_SUPPLY - transferAmount);
        assertEq(token.balanceOf(bob), transferAmount);
        assertEq(token.allowance(owner, alice), approveAmount - transferAmount);
    }

    function test_TransferFromInsufficientAllowance() public {
        uint256 approveAmount = 1000 * 1e18;
        uint256 transferAmount = 2000 * 1e18;
        
        vm.prank(owner);
        token.approve(alice, approveAmount);
        
        vm.prank(alice);
        vm.expectRevert("ERC20: insufficient allowance");
        token.transferFrom(owner, bob, transferAmount);
    }

    function test_TransferFromUnlimitedAllowance() public {
        uint256 transferAmount = 3000 * 1e18;
        
        vm.prank(owner);
        token.approve(alice, type(uint256).max);
        
        vm.prank(alice);
        token.transferFrom(owner, bob, transferAmount);
        
        // Allowance should still be max
        assertEq(token.allowance(owner, alice), type(uint256).max);
    }

    function test_Mint() public {
        uint256 mintAmount = 500_000 * 1e18;
        
        vm.prank(owner);
        token.mint(alice, mintAmount);
        
        assertEq(token.totalSupply(), INITIAL_SUPPLY + mintAmount);
        assertEq(token.balanceOf(alice), mintAmount);
    }

    function test_Burn() public {
        uint256 burnAmount = 100_000 * 1e18;
        
        vm.prank(owner);
        token.burn(burnAmount);
        
        assertEq(token.totalSupply(), INITIAL_SUPPLY - burnAmount);
        assertEq(token.balanceOf(owner), INITIAL_SUPPLY - burnAmount);
    }

    function test_TransferZeroAmount() public {
        uint256 initialBalance = token.balanceOf(owner);
        
        vm.prank(owner);
        token.transfer(alice, 0);
        
        assertEq(token.balanceOf(owner), initialBalance);
        assertEq(token.balanceOf(alice), 0);
    }

    function test_DoubleApproval() public {
        vm.prank(owner);
        token.approve(alice, 100);
        
        vm.prank(owner);
        token.approve(alice, 200);
        
        assertEq(token.allowance(owner, alice), 200);
    }
}