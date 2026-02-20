// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// import {Test} from "forge-std/Test.sol";
// import {StdInvariant} from "forge-std/StdInvariant.sol";

// import {IERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";

// import {DecentralizedStableCoin} from "../src/DecentralizedStableCoin.sol";
// import {DSCEngine} from "../src/DSCEngine.sol";
// import {HelperConfig} from "../script/HelperConfig.s.sol";
// import {DeployDSC} from "../script/DeployDSC.s.sol";

// contract InvariantsTest is Test, StdInvariant {
//     DeployDSC public deployer;
//     DSCEngine public engine;
//     DecentralizedStableCoin public dsc;
//     HelperConfig public config;

//     address weth;
//     address wbtc;

//     function setUp() external{
//         deployer = new DeployDSC();
//         (dsc,engine,config) = deployer.run();
//         (,,weth,wbtc,) = config.activeNetworkConfig();
//         // set target contract
//         targetContract(address(engine));
//     }

//     /**
//      * Invariant testing :
//      * Invariants of our protocol :
//      * 1. Total collateral value must be greater than total dsc supply
//      * 2. Getter view functions should never revert
//      * 3. Total DSC between the user and protocol after mint and redeem must be equal to the total DSC supply
//      */

//     // invariant testing

//     function test__Invariant__ProtocolCollateralValueMustBeGreaterThanDSscTotalSupply() public view {
//         uint256 totalSupply /** Total DSC supply */ = dsc.totalSupply();
//         // tokens deposited in the protocol
//         uint256 totalWethDeposited = IERC20(weth).balanceOf(address(engine));
//         uint256 totalWbtcDeposited = IERC20(wbtc).balanceOf(address(engine));
//         // total value of collateral in USD
//         uint256 wethValue = engine.getUsdValue(weth,totalWethDeposited);
//         uint256 wbtcValue = engine.getUsdValue(wbtc,totalWbtcDeposited);
//         uint256 totalCollateralValueInUsd = wethValue + wbtcValue;
//         // total collateral value must be greater than total dsc supply
//         assert(totalCollateralValueInUsd >= totalSupply);
//     }
// }
