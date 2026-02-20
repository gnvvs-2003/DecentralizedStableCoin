//SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {
    AggregatorV3Interface
} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

/**
 * @title OracleLib
 * @author gnvvs-2003
 * This library is used to check the chainlink oracle for stale data (Data or pricefeed data that has no change for a long time)
 * If the prices are being stale we hope to pause the functionality of the contract
 * If price is stale functions will revert and render the DSCEngine contract no longer usable
 * We want to freeze the DSCEngine contract in case of stale pricefeed data
 * So if the chainlink oracle explodes and you have a lot of money(collateral) locked in your protocol [ we need to avoid it ]
 */
library OracleLib {
    uint256 private constant TIMEOUT = 3 hours; // 3*60*60 seconds = 10800 seconds

    function staleCheckLatestRoundData(AggregatorV3Interface priceFeed)
        internal
        view
        returns (uint80, int256, uint256, uint256, uint80)
    {
        (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound) =
            priceFeed.latestRoundData();
        uint256 secondsSince = block.timestamp - updatedAt;
        if (secondsSince > TIMEOUT) {
            revert OracleLib__StalePriceFeed();
        }
        return (roundId, answer, startedAt, updatedAt, answeredInRound);
    }

    error OracleLib__StalePriceFeed();
}
