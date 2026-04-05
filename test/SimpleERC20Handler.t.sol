// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/SimpleERC20.sol";

contract SimpleERC20Handler is Test {
    SimpleERC20 public token;
    
    uint256 public ghost_totalMinted;
    uint256 public ghost_totalBurned;
    mapping(address => uint256) public ghost_netBalance;
    
    mapping(bytes4 => uint256) public callCount;
    
    address[] public users;
    
    constructor(SimpleERC20 _token) {
        token = _token;
        
        for (uint256 i = 0; i < 5; i++) {
            users.push(makeAddr(string(abi.encodePacked("user", i))));
            vm.deal(users[i], 100 ether);
        }
    }
    
    modifier useActor(uint256 actorSeed) {
        address actor = users[bound(actorSeed, 0, users.length - 1)];
        vm.startPrank(actor);
        _;
        vm.stopPrank();
    }
    
    function mint(uint256 amount, uint256 actorSeed) external useActor(actorSeed) {
        uint256 actorIndex = bound(actorSeed, 0, users.length - 1);
        amount = bound(amount, 1, 1_000_000 * 1e18);
        callCount[this.mint.selector]++;
        
        token.mint(users[actorIndex], amount);
        
        ghost_totalMinted += amount;
        ghost_netBalance[users[actorIndex]] += amount;
    }
    
    function burn(uint256 amount, uint256 actorSeed) external useActor(actorSeed) {
        uint256 actorIndex = bound(actorSeed, 0, users.length - 1);
        uint256 balance = token.balanceOf(users[actorIndex]);
        if (balance == 0) return;
        
        amount = bound(amount, 1, balance);
        callCount[this.burn.selector]++;
        
        token.burn(amount);
        
        ghost_totalBurned += amount;
        ghost_netBalance[users[actorIndex]] -= amount;
    }
    
    function transfer(uint256 amount, uint256 fromSeed, uint256 toSeed) external useActor(fromSeed) {
        uint256 fromIndex = bound(fromSeed, 0, users.length - 1);
        uint256 fromBalance = token.balanceOf(users[fromIndex]);
        if (fromBalance == 0) return;
        
        amount = bound(amount, 1, fromBalance);
        uint256 toIndex = bound(toSeed, 0, users.length - 1);
        address to = users[toIndex];
        
        callCount[this.transfer.selector]++;
        
        token.transfer(to, amount);
        
        ghost_netBalance[users[fromIndex]] -= amount;
        ghost_netBalance[to] += amount;
    }
    
    function approve(uint256 amount, uint256 ownerSeed, uint256 spenderSeed) external useActor(ownerSeed) {
        amount = bound(amount, 0, type(uint256).max);
        address spender = users[bound(spenderSeed, 0, users.length - 1)];
        
        callCount[this.approve.selector]++;
        
        token.approve(spender, amount);
    }
    
    function transferFrom(uint256 amount, uint256 ownerSeed, uint256 spenderSeed, uint256 toSeed) external {
        address owner = users[bound(ownerSeed, 0, users.length - 1)];
        address spender = users[bound(spenderSeed, 0, users.length - 1)];
        address to = users[bound(toSeed, 0, users.length - 1)];
        
        uint256 allowance = token.allowance(owner, spender);
        if (allowance == 0) return;
        
        amount = bound(amount, 1, allowance);
        uint256 ownerBalance = token.balanceOf(owner);
        if (ownerBalance == 0) return;
        amount = bound(amount, 1, ownerBalance);
        
        callCount[this.transferFrom.selector]++;
        
        vm.prank(spender);
        token.transferFrom(owner, to, amount);
        
        ghost_netBalance[owner] -= amount;
        ghost_netBalance[to] += amount;
    }

    function getUsers() external view returns (address[] memory) {
        return users;
    }
    
    function callSummary() external view {
        console.log("=== Handler Call Summary ===");
        console.log("mint calls:", callCount[this.mint.selector]);
        console.log("burn calls:", callCount[this.burn.selector]);
        console.log("transfer calls:", callCount[this.transfer.selector]);
        console.log("approve calls:", callCount[this.approve.selector]);
        console.log("transferFrom calls:", callCount[this.transferFrom.selector]);
        console.log("Total minted:", ghost_totalMinted);
        console.log("Total burned:", ghost_totalBurned);
        console.log("Net supply delta:", ghost_totalMinted - ghost_totalBurned);
    }
}
