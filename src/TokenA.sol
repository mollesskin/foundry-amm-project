// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./SimpleERC20.sol";

contract TokenA is SimpleERC20 {
    constructor(uint256 initialSupply) SimpleERC20("Token A", "TKA", initialSupply) {}
}
