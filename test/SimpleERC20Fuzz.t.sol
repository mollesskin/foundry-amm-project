// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/SimpleERC20.sol";

contract SimpleERC20FuzzTest is Test {
    SimpleERC20 public token;
    address public owner = address(0x123);
    address public alice = address(0x456);
    address public bob = address(0x789);
    uint256 public constant INITIAL_SUPPLY = 1_000_000 * 1e18;

    function setUp() public {
        vm.prank(owner);
        token = new SimpleERC20("Test Token", "TEST", INITIAL_SUPPLY);
    }

    function testFuzz_Transfer(uint96 randomAmount) public {
        uint256 amount = bound(randomAmount, 0, token.balanceOf(owner));
        
        uint256 ownerBalanceBefore = token.balanceOf(owner);
        uint256 aliceBalanceBefore = token.balanceOf(alice);
        
        vm.prank(owner);
        token.transfer(alice, amount);
        
        assertEq(token.balanceOf(owner), ownerBalanceBefore - amount);
        assertEq(token.balanceOf(alice), aliceBalanceBefore + amount);
    }

    function testFuzz_TransferFrom(uint96 randomAmount, uint96 randomAllowance) public {
        uint256 amount = bound(randomAmount, 0, INITIAL_SUPPLY / 2);
        uint256 allowanceAmount = bound(randomAllowance, amount, INITIAL_SUPPLY);
       
        vm.prank(owner);
        token.approve(alice, allowanceAmount);
        
        uint256 ownerBalanceBefore = token.balanceOf(owner);
        uint256 bobBalanceBefore = token.balanceOf(bob);
        
        vm.prank(alice);
        token.transferFrom(owner, bob, amount);
        
        assertEq(token.balanceOf(owner), ownerBalanceBefore - amount);
        assertEq(token.balanceOf(bob), bobBalanceBefore + amount);
    }

    function testFuzz_Approve(uint96 randomAmount) public {
        uint256 amount = bound(randomAmount, 0, type(uint96).max);
        
        vm.prank(owner);
        token.approve(alice, amount);
        
        assertEq(token.allowance(owner, alice), amount);
    }

    function testFuzz_Mint(uint96 randomAmount) public {
        vm.assume(randomAmount > 0);
        uint256 amount = uint256(randomAmount);
        
        uint256 totalSupplyBefore = token.totalSupply();
        
        vm.prank(owner);
        token.mint(alice, amount);
        
        assertEq(token.totalSupply(), totalSupplyBefore + amount);
        assertEq(token.balanceOf(alice), amount);
    }

    function testFuzz_MintToZeroAddress(uint96 randomAmount) public {
        vm.assume(randomAmount > 0);
        
        vm.prank(owner);
        vm.expectRevert("ERC20: mint to zero address");
        token.mint(address(0), randomAmount);
    }

    function testFuzz_TransferFromZeroAddress(uint96 randomAmount) public {
        vm.assume(randomAmount > 0);
        
        vm.prank(address(0));
        vm.expectRevert("ERC20: transfer from zero address");
        token.transfer(alice, randomAmount);
    }
}
