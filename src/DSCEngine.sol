// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {ReentrancyGuard} from "lib/openzeppelin-contracts/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";

import {
    AggregatorV3Interface
} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

import {DecentralizedStableCoin} from "./DecentralizedStableCoin.sol";
import {OracleLib} from "./libraries/OracleLib.sol";

/**
 * @title DSCEngine
 * @author gnvvs-2003
 * This contract maintains the minting and burning of the stable coin
 * Aspects included : minting,burning,collaterizing,liquidating
 * The stable coin has the properties of
 * - Dollar pegged
 * - Algorithmically stable
 * - Exogeous collaterized
 * The system should always be over collaterized i.e value of collateral > value of stable coin backed by these collateral
 * Functional logics : minting ,redeeming ,liquidating account ,view accountholder health factor ,deposit collateral ,withdraw collateral
 * @notice This contract is based on the MakerDAO's DAI stablecoin system
 * Users will deposit collateral greater than the value of DSC they mint.If their collateral value falls or becomes undercollateralized (i.e broken healthfactor) another user can liquidate the position by paying back the DSC
 * This will net the liquidator the difference in the DSC value and the collateral value in profit as incentive for securing the protocol
 * A Successful Liquidation Example:
 * User Debt: 2,000 DSC.
 * Collateral Value: $2,500 (Health factor is dropping).
 * Liquidation Bonus: 10%.
 * The Trade: The Liquidator pays 2,000 DSC (worth $2,000).
 * The Liquidator receives $2,200 worth of ETH ($2,000 to cover the debt + $200 bonus).
 * Liquidator Profit: $200.
 * Remaining Collateral: $300 stays in the protocol or is returned to the original user (depending on your specific logic).
 */

contract DSCEngine is ReentrancyGuard {
    // types
    using OracleLib for AggregatorV3Interface; // This ensures the contract go to pause when the prices go stale
    // immutable variables
    DecentralizedStableCoin private immutable i_dsc;
    // constants
    uint256 private constant ADDITIONAL_FEED_PRECISION = 1e10;
    uint256 private constant PRECISION = 1e18;
    uint256 private constant LIQUIDATION_THRESHOLD = 50;
    uint256 private constant LIQUIDATION_PRECISION = 100;
    uint256 private constant MIN_HEALTH_FACTOR = 1;
    uint256 private constant LIQUIDATION_BONUS = 10;

    // private state variables
    mapping(address token => address priceFeed) private s_priceFeeds;
    mapping(address user => mapping(address token => uint256 amount)) private s_collateralDeposited;
    mapping(address user => uint256 amountDscMinted) private s_DSCMinted;

    address[] private s_collateralTokens;

    // construtor
    constructor(address[] memory tokenAddresses, address[] memory priceFeedAddress, address dscAddress) {
        if (tokenAddresses.length != priceFeedAddress.length) {
            revert DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeEqualLength();
        }
        for (uint256 i = 0; i < tokenAddresses.length; i++) {
            s_priceFeeds[tokenAddresses[i]] = priceFeedAddress[i]; // mapping b/n pricefeed addresses and token addresses
            s_collateralTokens.push(tokenAddresses[i]); // adds all the acceptable token addresss
        }
        i_dsc = DecentralizedStableCoin(dscAddress);
    }

    // modifiers
    modifier moreThanZero(uint256 amount) {
        if (amount <= 0) {
            revert DSCEngine__AmountMustBeGreaterThanZero();
        }
        _;
    }

    modifier isAllowedToken(address token) {
        if (s_priceFeeds[token] == address(0)) {
            revert DSCEngine__TokenNotAllowed();
        }
        _;
    }

    // external functions
    /**
     * @param tokenCollateralAddress address of token collateral to deposit
     * @param amountCollateral amount of collateral to be deposited
     * @param amountDscToMint amount of dsc to mint from contract to user
     * @notice This function will deposit the collateral amount and mint the dsc amount in a single transactions
     */
    function depositCollateralAndMintDsc(
        address tokenCollateralAddress,
        uint256 amountCollateral,
        uint256 amountDscToMint
    ) external {
        depositCollateral(tokenCollateralAddress, amountCollateral);
        mintDsc(amountDscToMint);
    }

    /**
     * @param tokenCollateralAddress The address of the collateral token
     * @param amountCollateral The amount of collateral to deposit
     */
    function depositCollateral(address tokenCollateralAddress, uint256 amountCollateral)
        public
        moreThanZero(amountCollateral)
        isAllowedToken(tokenCollateralAddress)
        nonReentrant
    {
        // update the collateral deposited
        s_collateralDeposited[msg.sender][tokenCollateralAddress] += amountCollateral;
        // emit the event
        emit CollateralDeposited(msg.sender, tokenCollateralAddress, amountCollateral);
        // move the deposit collateral to the contract
        bool success = IERC20(tokenCollateralAddress).transferFrom(msg.sender, address(this), amountCollateral);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
    }

    /**
     * @param tokenCollateralAddress : Address of the collateral token
     * @param amountCollateral : Amount of collateral
     * @param amountDscToBurn : Amount of DSC user wants to send back to contract
     * This function burn the dsc and transfer collateral to user
     */
    function redeemCollateralForDsc(address tokenCollateralAddress, uint256 amountCollateral, uint256 amountDscToBurn)
        external
        moreThanZero(amountCollateral)
        moreThanZero(amountDscToBurn)
        nonReentrant
    {
        burnDsc(amountDscToBurn);
        redeemCollateral(tokenCollateralAddress, amountCollateral);
    }

    /**
     * @notice This function allows users to redeem their collateral from the contract
     * This function checks the withdrawing amount for health factor
     * only if the health factor doesnot breaks after the redeem collateral or transfer requested collateral this function is completed successfully
     * Else the whole transaction is reverted with the user current collateral value
     */
    function redeemCollateral(address tokenCollateralAddress, uint256 amountCollateral)
        public
        moreThanZero(amountCollateral)
        nonReentrant
    {
        _redeemCollateral(tokenCollateralAddress, amountCollateral, msg.sender, msg.sender);
        // check health factor
        _revertIfHealthFactorIsBroken(msg.sender);
    }

    function burnDsc(uint256 amount) public moreThanZero(amount) nonReentrant {
        _burnDsc(amount, msg.sender, msg.sender);
        _revertIfHealthFactorIsBroken(msg.sender); // OPTIONAL
    }

    /**
     * @param collateral : The ERC20 token address of the collateral we have used as the protocol solvent
     * This is the collateral that we are going to take from the user and reward to liquidator
     * In return liquidator have to burn your DSC to pay off the user debt
     * @param user user who is insolvent (user whose health factor is broken)
     * @param debtToCover Amount DSC liquidator has to burn to liquidate the insolvent user
     * @notice Liquidation bonus of 10% is given to liquidator
     * @notice This function working assumes that the protocol will be roughly 150% overcollaterized inorder to make this work
     * Working of the function : checks the user health factor
     * If the health factor > MINIMUM_HEALTH_FACTOR : liquidation not possible
     * If the health factor < MINIMUM_HEALTH_FACTOR : liquidation possible
     * burn the dsc debt of the user covered by the liquidator
     * calculate the collateral value in USD which is equal to the debt in USD
     * transfer the equivalent collateral to the liquidator
     * update the balance of the user and liquidator
     */
    function liquidate(address collateral, address user, uint256 debtToCover)
        external
        moreThanZero(debtToCover)
        nonReentrant
    {
        uint256 startingUserHealthFactor = _healthFactor(user);
        if (startingUserHealthFactor > MIN_HEALTH_FACTOR) {
            revert DSCEngine__HealthFactorIsGood();
        }
        uint256 tokenAmountFromDebtCovered = getTokenAmountFromUsd(collateral, debtToCover);
        // bonus of 10% is given to liquidator
        uint256 bonusCollateral = (tokenAmountFromDebtCovered * LIQUIDATION_BONUS) / LIQUIDATION_PRECISION;
        uint256 totalCollateralRedeemed = tokenAmountFromDebtCovered + bonusCollateral;
        _redeemCollateral(collateral, totalCollateralRedeemed, user, msg.sender);
        _burnDsc(debtToCover, user, msg.sender);
        uint256 endingUserHealthFactor = _healthFactor(user);
        if (endingUserHealthFactor <= startingUserHealthFactor) {
            revert DSCEngine__HealthFactorNotImproved();
        }
        _revertIfHealthFactorIsBroken(user);
    }

    function getCollateralBalanceOfUser(address user, address token)
        external
        view
        returns (
            uint256 /**
             * collateral balance of specified tokens
             */
        )
    {
        return s_collateralDeposited[user][token];
    }

    function getAccountInformation(address user)
        external
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUsd)
    {
        return _getAccountInformation(user);
    }

    // public functions
    function getTokenAmountFromUsd(address token, uint256 usdAmountInWei) public view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(s_priceFeeds[token]);
        // using OracleLib to check if the pricefeed is stale
        (, int256 price,,,) = priceFeed.staleCheckLatestRoundData();
        return (usdAmountInWei * PRECISION) / (uint256(price) * ADDITIONAL_FEED_PRECISION);
    }

    /**
     * @param amountDscToMint The amount of DSC to mint
     * You can only mint DSC if you have enough collateral
     */
    function mintDsc(uint256 amountDscToMint) public moreThanZero(amountDscToMint) nonReentrant {
        // need to check health factor before minting DSC
        s_DSCMinted[msg.sender] += amountDscToMint;
        _revertIfHealthFactorIsBroken(msg.sender);
        // minting
        bool minted = i_dsc.mint(msg.sender, amountDscToMint);
        if (!minted) {
            revert DSCEngine__MintFailed();
        }
    }

    function getAccountCollateralValue(address user) public view returns (uint256 totalCollateralValueInUsd) {
        // we need to convert each token to usd
        for (uint256 i = 0; i < s_collateralTokens.length; i++) {
            address token = s_collateralTokens[i];
            uint256 amount = s_collateralDeposited[user][token];
            totalCollateralValueInUsd += getUsdValue(token, amount);
        }
        return totalCollateralValueInUsd;
    }

    function getUsdValue(address token, uint256 amount)
        public
        view
        returns (
            uint256 /**
                     * token amount in usd
                     */
        )
    {
        // uses chainlink
        AggregatorV3Interface priceFeed = AggregatorV3Interface(s_priceFeeds[token]);
        // using OracleLib to check if the pricefeed is stale
        (, int256 price,,,) = priceFeed.staleCheckLatestRoundData();
        return ((uint256(price) * ADDITIONAL_FEED_PRECISION) * amount) / PRECISION;
    }

    // internal view functions
    function _revertIfHealthFactorIsBroken(address user) internal view {
        uint256 healthFactor = _healthFactor(user);
        if (healthFactor < MIN_HEALTH_FACTOR) {
            revert DSCEngine__HealthFactorIsBroken(healthFactor);
        }
    }

    function _healthFactor(address user) internal view returns (uint256) {
        // here we need total DSC minted and total collateral value
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = _getAccountInformation(user);
        /**
         * Health factor calculation example
         * user deposits 150USD worth collateral
         * user wants to mint 100USD worth DSC
         * => health factor = (150*50)/100 = 75
         * =>75/100 < 1 => cannot be proceeded
         * Successful transfer
         * user deposited 200USD worth of collateral and mints 100USD worth of DSC
         * => (200*50)/100 = 100
         * => 100/100 = 1 => can be proceeded
         * "With liquidation threshold of 200% over collaterization user needs to deposit 2x amount of tokens(worth in USD) for taking x amount of DSC(worth in USD)"
         * health factor < 1 => risk of being liquidated
         */
        if (totalDscMinted == 0) return type(uint256).max; // when no DSC is minted then HealthFactor is at max
        uint256 collateralAdjustedForThreshold = (collateralValueInUsd * LIQUIDATION_THRESHOLD) / LIQUIDATION_PRECISION; // max collateral we can take out
        return (collateralAdjustedForThreshold * PRECISION) / totalDscMinted;
    }

    function _getAccountInformation(address user)
        private
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUSD)
    {
        totalDscMinted = s_DSCMinted[user];
        collateralValueInUSD = getAccountCollateralValue(user);
    }

    function _redeemCollateral(address tokenCollateralAddress, uint256 amountCollateral, address from, address to)
        private
    {
        s_collateralDeposited[from][tokenCollateralAddress] -= amountCollateral;
        emit CollateralRedeemed(msg.sender, to, tokenCollateralAddress, amountCollateral);
        bool transferCollateral = IERC20(tokenCollateralAddress).transfer(to, amountCollateral);
        if (!transferCollateral) {
            revert DSCEngine__TransferFailed();
        }
    }

    function _burnDsc(
        uint256 amountDscToBurn,
        address onBehalfOf,
        /**
         * user
         */
        address dscFrom /**
                         * liquidator
                         */
    )
        public
    {
        s_DSCMinted[onBehalfOf] -= amountDscToBurn;
        bool success = i_dsc.transferFrom(dscFrom, address(this), amountDscToBurn);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
        i_dsc.burn(amountDscToBurn);
    }

    function getUserDsc(address user) public view returns (uint256) {
        return s_DSCMinted[user];
    }

    // constant variables getter functions
    function getPrecision() external pure returns (uint256) {
        return PRECISION;
    }

    function getAdditionalFeedPrecision() external pure returns (uint256) {
        return ADDITIONAL_FEED_PRECISION;
    }

    function getLiquidationThreshold() external pure returns (uint256) {
        return LIQUIDATION_THRESHOLD;
    }

    function getLiquidationBonus() external pure returns (uint256) {
        return LIQUIDATION_BONUS;
    }

    function getLiquidationPrecision() external pure returns (uint256) {
        return LIQUIDATION_PRECISION;
    }

    function getMinHealthFactor() external pure returns (uint256) {
        return MIN_HEALTH_FACTOR;
    }

    function getCollateralTokens() external view returns (address[] memory) {
        return s_collateralTokens;
    }

    function getDsc() external view returns (address) {
        return address(i_dsc);
    }

    function getCollateralTokenPriceFeed(address token) external view returns (address) {
        return s_priceFeeds[token];
    }

    function getHealthFactor(address user) external view returns (uint256) {
        return _healthFactor(user);
    }

    // events
    event CollateralDeposited(address indexed user, address indexed token, uint256 indexed amount);
    event CollateralRedeemed(
        address indexed redeemedFrom, address indexed redeemedTo, address indexed token, uint256 amount
    );
    // errors
    error DSCEngine__AmountMustBeGreaterThanZero();
    error DSCEngine__TokenNotAllowed();
    error DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeEqualLength();
    error DSCEngine__TransferFailed();
    error DSCEngine__HealthFactorIsBroken(uint256 userHealthFactor);
    error DSCEngine__MintFailed();
    error DSCEngine__HealthFactorIsGood();
    error DSCEngine__HealthFactorNotImproved();
}
