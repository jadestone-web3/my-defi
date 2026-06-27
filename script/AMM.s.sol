// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Script, console} from "forge-std/Script.sol";
import {SimpleToken, AMMPair, AMMFactory} from "../src/AMM.sol";

/**
 * @title DeployAMM
 * @dev 部署 AMM 合约的脚本
 */
contract DeployAMM is Script {
    function run() public {
        uint256 deployerPrivateKey = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
        address deployer = vm.addr(deployerPrivateKey);

        vm.startBroadcast(deployerPrivateKey);

        // 1. 部署两个测试代币
        SimpleToken tokenA = new SimpleToken("Token A", "TKNA", 18, 10000 * 10**18);
        SimpleToken tokenB = new SimpleToken("Token B", "TKNB", 18, 10000 * 10**18);

        console.log("Token A deployed at:", address(tokenA));
        console.log("Token B deployed at:", address(tokenB));

        // 2. 部署 Factory
        AMMFactory factory = new AMMFactory();
        console.log("Factory deployed at:", address(factory));

        // 3. 通过 Factory 创建交易对
        address pair = factory.createPair(address(tokenA), address(tokenB));
        console.log("Pair deployed at:", pair);

        // 4. 给测试用户一些代币
        address testUser = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;
        tokenA.transfer(testUser, 1000 * 10**18);
        tokenB.transfer(testUser, 1000 * 10**18);

        console.log("Test user balance of Token A:", tokenA.balanceOf(testUser));
        console.log("Test user balance of Token B:", tokenB.balanceOf(testUser));

        // 5. 授权 Pair 合约可以操作用户代币
        tokenA.approve(pair, type(uint256).max);
        tokenB.approve(pair, type(uint256).max);

        vm.stopBroadcast();

        console.log("\n========== Deployment Summary ==========");
        console.log("Token A:", address(tokenA));
        console.log("Token B:", address(tokenB));
        console.log("Factory:", address(factory));
        console.log("Pair:", pair);
        console.log("Test User:", testUser);
        console.log("=========================================\n");
    }
}