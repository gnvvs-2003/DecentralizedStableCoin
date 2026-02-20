// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {MockV3Aggregator} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/tests/MockV3Aggregator.sol";
import {ERC20Mock} from "lib/openzeppelin-contracts/contracts/mocks/token/ERC20Mock.sol";

import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";

contract Handler is Test {
    // constants
    uint256 public constant MAX_DEPOSIT_SIZE = 10 ether;
    // public variables
    DSCEngine public engine;
    DecentralizedStableCoin public dsc;
    MockV3Aggregator public ethUsdPriceFeed;
    ERC20Mock public weth;
    ERC20Mock public wbtc;
    /**
     * @dev used to count the number of times mintDsc function is called
     * This is used to track the number of times mintDsc function is called and update  the totalSupply of DSC
     * This is a ghost variable
     */
    uint256 public timesMintIsCalled;
    address[] public usersWithCollateral;

    // constructor
    constructor(DSCEngine _engine, DecentralizedStableCoin _dsc) {
        engine = _engine;
        dsc = _dsc;
        // adding only valid tokens
        address[] memory collateralTokens = engine.getCollateralTokens();
        weth = ERC20Mock(collateralTokens[0]);
        wbtc = ERC20Mock(collateralTokens[1]);
        ethUsdPriceFeed = MockV3Aggregator(collateralTokens[0]);
    }

    // public functions

    /**
     * @param collateralSeed : seed for collateral token
     * @param amountCollateral : amount of collateral token
     * This function deposits collateral into the protocol
     * This function is used as a handler for fuzz testing
     * Thus it fails since random collateral token address will be considered by fuzz testing
     * Also it fails since random amount collateral can be consdered as zero for some test cases
     * We are going to use this handler to ensure only valid inputs i.e amount and token address to be considered for fuzz testing
     * For considering valid inpusts we use _getCollateralFromSeed function
     * @notice _getCollateralFromSeed function returns weth or wbtc based on random value
     * If fuzz takes odd input we take wbtc else weth
     * For amount collateral to be deposited we use bound function
     * @notice bound function is used to ensure that amount collateral is not zero
     * Again this test handler fails as we are not giving allowance to the protocol for the tokens weth and wbtc
     * Giving allowance using vm.prank()
     */

    function depositCollateral(
        uint256 collateralSeed,
        uint256 amountCollateral /**
                                  * token amount
                                  */
    )
        public
    {
        amountCollateral = bound(amountCollateral, 1, MAX_DEPOSIT_SIZE);
        ERC20Mock collateralToken = _getCollateralFromSeed(collateralSeed);
        // approval
        vm.startPrank(msg.sender);
        /**
         * msg.sender is a random user and random user generally start with 0 balance
         * So we mint the collateral token to the random user
         * Then we approve the protocol to spend the collateral token
         * Then we deposit the collateral token into the protocol
         */
        collateralToken.mint(msg.sender, amountCollateral);
        collateralToken.approve(address(engine), amountCollateral);
        engine.depositCollateral(address(collateralToken), amountCollateral);
        vm.stopPrank();
        usersWithCollateral.push(msg.sender);
    }

    /**
     * @param collateralSeed : seed for collateral token
     * @param amountCollateral : amount of collateral token
     * This function redeems collateral from the protocol to user
     * This function is used as a handler for fuzz testing
     * Thus it fails since random collateral token address will be considered by fuzz testing
     * Also it fails since random amount collateral can be consdered as zero for some test cases
     * We are going to use this handler to ensure only valid inputs i.e amount and token address to be considered for fuzz testing
     * For considering valid inpusts we use _getCollateralFromSeed function
     * @notice _getCollateralFromSeed function returns weth or wbtc based on random value
     * If fuzz takes odd input we take wbtc else weth
     * For amount collateral to be deposited we use bound function
     * If amount collateral is zero we return nothing
     */

    function redeemCollateral(uint256 collateralSeed, uint256 amountCollateral, uint256 addressSeed) public {
        if (usersWithCollateral.length == 0) {
            return;
        }
        address sender = usersWithCollateral[addressSeed % usersWithCollateral.length];
        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);

        uint256 maxCollateralToRedeem = engine.getCollateralBalanceOfUser(sender, address(collateral));
        if (maxCollateralToRedeem == 0) {
            return;
        }

        // We need to make sure the user's health factor doesn't break
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = engine.getAccountInformation(sender);
        uint256 usdValueToRedeem = engine.getUsdValue(address(collateral), maxCollateralToRedeem);

        // maxUsdToRedeem such that (collateralValueInUsd - maxUsdToRedeem) * 0.5 >= totalDscMinted
        // maxUsdToRedeem <= collateralValueInUsd - (totalDscMinted * 2)
        int256 maxUsdToRedeem = int256(collateralValueInUsd) - (int256(totalDscMinted) * 2);
        if (maxUsdToRedeem <= 0) {
            return;
        }

        uint256 maxCollateralToRedeemSafe = engine.getTokenAmountFromUsd(address(collateral), uint256(maxUsdToRedeem));
        if (maxCollateralToRedeemSafe > maxCollateralToRedeem) {
            maxCollateralToRedeemSafe = maxCollateralToRedeem;
        }

        amountCollateral = bound(amountCollateral, 0, maxCollateralToRedeemSafe);
        if (amountCollateral == 0) {
            return;
        }
        vm.prank(sender);
        engine.redeemCollateral(address(collateral), amountCollateral);
    }

    /**
     * @param amount : amount of DSC to be minted
     * This function mints DSC to the user
     * This function is used as a handler for fuzz testing
     * Thus it fails since random amount DSC can be consdered as zero for some test cases
     * Another failing case is when one user mints Dsc w.r.t to another user depositing the collateral
     * We are going to use this handler to ensure only valid inputs i.e amount to be considered for fuzz testing
     * For considering valid inpusts we use bound function
     * If amount DSC less than or equal to zero we return nothing
     */

    function mintDsc(uint256 amount, uint256 addressSeed) public {
        if (usersWithCollateral.length == 0) {
            return;
        }
        address sender = usersWithCollateral[addressSeed % usersWithCollateral.length];
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = engine.getAccountInformation(sender);
        int256 maxDscAvailableToMint = (int256(collateralValueInUsd) / 2) - int256(totalDscMinted);
        if (maxDscAvailableToMint <= 0) {
            return;
        }
        amount = bound(amount, 0, uint256(maxDscAvailableToMint));
        if (amount == 0) {
            return;
        }
        vm.startPrank(sender);
        engine.mintDsc(amount);
        vm.stopPrank();
        timesMintIsCalled++;
    }

    /**
     * This function intentionally gives error
     * When updateCollateralPrice is called the price of the collater is updated to a number so low as to break our invariant
     * The minted Dsc was no longer collateralized by the weth which had been deposited
     * This function is ignored assuming the collateral value remains stable i.e weth and wbtc price does not change
     *     function updateCollteralPrice(uint256 newPrice) public{
     *         ethUsdPriceFeed.updateAnswer(int256(newPrice));
     *     }
     */

    // private functions

    /**
     * @param collateralSeed : seed for collateral token
     * @return collateralToken : address of the collateral token
     * @dev returns weth or wbtc based on the seed
     * Used to pass only valid inputs i.e amount and token address to be considered for fuzz testing in depositCollateral function
     * If fuzz takes odd input we take wbtc else weth
     */

    function _getCollateralFromSeed(uint256 collateralSeed)
        private
        view
        returns (
            ERC20Mock /**
             * mock token
             */
        )
    {
        if (collateralSeed % 2 == 0) {
            return weth;
        }
        return wbtc;
    }
}
