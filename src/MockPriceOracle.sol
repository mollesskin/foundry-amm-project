// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract MockPriceOracle {
    mapping(address => uint256) public price;

    function setPrice(address token, uint256 newPrice) external {
        require(newPrice > 0, "Oracle: zero price");
        price[token] = newPrice;
    }

    function getPrice(address token) external view returns (uint256) {
        uint256 tokenPrice = price[token];
        require(tokenPrice > 0, "Oracle: missing price");
        return tokenPrice;
    }
}
