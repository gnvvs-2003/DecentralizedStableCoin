// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/*
 * @title DecentralizedStableCoin
 * @author gnvvs-2003
 * Collateral : Exogeneous (ETH and BTC)
 * minting : algorithmic
 * relative stability : pegged to USD
 * Follows ERC20
 */

import {ERC20, ERC20Burnable} from "lib/openzeppelin-contracts/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {Ownable} from "lib/openzeppelin-contracts/contracts/access/Ownable.sol";

contract DecentralizedStableCoin is ERC20Burnable, Ownable {
    // Constructors
    constructor() ERC20("DecentralizedStableCoin", "DSC") Ownable(msg.sender) {}

    // external functions
    function mint(address _to, uint256 _amount) external onlyOwner returns (bool) {
        if (_to == address(0)) {
            revert DecentralizedStableCoin__NotZeroAddress();
        }
        if (_amount <= 0) {
            revert DecentralizedStableCoin__AmountMustBeGreaterThanZero();
        }
        _mint(_to, _amount);
        return true;
    }

    // public functions
    function burn(
        uint256 _amount /**
                         * amount of tokens
                         */
    )
        public
        override
        onlyOwner
    {
        uint256 balance = balanceOf(msg.sender);
        if (_amount <= 0) {
            revert DecentralizedStableCoin__AmountMustBeGreaterThanZero();
        }
        if (_amount > balance) {
            revert DecentralizedStableCoin__AmountMustBeLessThanBalance();
        }
        super.burn(_amount);
    }

    // errors
    error DecentralizedStableCoin__NotZeroAddress();
    error DecentralizedStableCoin__AmountMustBeGreaterThanZero();
    error DecentralizedStableCoin__AmountMustBeLessThanBalance();
}
