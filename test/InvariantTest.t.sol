// SPDX-License-Identifier: MIT

//1. the total supply of dsc should be less than the total value of collateral
//2. getter fxns should not revert <- Evergreen test

pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";
import {DSCEngine} from "../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../src/DecentralizedStableCoin.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {HelperConfig} from "../script/HelperConfig.s.sol";
import {DeployDSC} from "../script/DeployDSC.s.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Handler} from "./Handler.t.sol";
import {console} from "forge-std/console.sol";

contract InvariantTest is StdInvariant, Test {
    DeployDSC deployer;
    DecentralizedStableCoin dsc;
    DSCEngine dsce;
    HelperConfig config;
    address weth;
    address wbtc;
    Handler handler;

    function setUp() public {
        deployer = new DeployDSC();
        (dsc, dsce, config) = deployer.run();
        (,,weth, wbtc, ) = config.activeNetworkConfig();
        handler = new Handler(dsce, dsc);
        // targetContract(address(dsce));
        targetContract(address(handler));
    }

    function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
        uint256 totalSupply = dsc.totalSupply();
        uint256 totalWethDeposited = IERC20(weth).balanceOf(address(dsce));
        uint256 totalBtcDeposited = IERC20(wbtc).balanceOf(address(dsce));

        uint256 totalWethValue = dsce.getUsdValue(weth, totalWethDeposited);
        uint256 totalBtcValue = dsce.getUsdValue(wbtc, totalBtcDeposited);
        console.log("Total Supply: ", totalSupply);
        console.log("Total WETH Deposited: ", totalWethDeposited);
        console.log("Total BTC Deposited: ", totalBtcDeposited);
        console.log("Times Mint Called: ", handler.timesMintCalled()); 
        assert(totalWethValue + totalBtcValue >= totalSupply);
    }

    function invariant_gettersShouldNotRevert() public view {
        dsce.getAccountCollateralValue(msg.sender);
        dsce.getAccountInformation(msg.sender);
        dsce.getCollateralBalanceOfUser(weth, msg.sender);
        dsce.getCollateralBalanceOfUser(wbtc, msg.sender);
        dsce.getCollateralTokens();
        dsce.getUsdValue(weth, 1e18);
        dsce.getUsdValue(wbtc, 1e8);
    }
}
