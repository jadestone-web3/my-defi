// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Script, console} from "forge-std/Script.sol";
import {SimpleToken, AMMPair, AMMFactory} from "../src/AMM.sol";

contract TestAMM is Script {
    address constant TOKEN_A = 0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6;
    address constant TOKEN_B = 0x8A791620dd6260079BF849Dc5567aDC3F2FdC318;
    address constant PAIR = 0x6F1216D1BFe15c98520CA1434FC1d9D57AC95321;
    address constant TEST_USER = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;
    uint256 constant TEST_USER_KEY = 0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a;

    function run() public {
        SimpleToken tokenA = SimpleToken(TOKEN_A);
        SimpleToken tokenB = SimpleToken(TOKEN_B);
        AMMPair pair = AMMPair(PAIR);

        // 自动识别 token0/token1
        bool isTokenA0 = pair.token0() == TOKEN_A;
        console.log("Token A is token0:", isTokenA0);

        console.log("=== AMM Test ===");
        console.log("1. Initial - A:", tokenA.balanceOf(TEST_USER) / 1e18, "B:", tokenB.balanceOf(TEST_USER) / 1e18);

        vm.startBroadcast(TEST_USER_KEY);

        tokenA.approve(PAIR, type(uint256).max);
        tokenB.approve(PAIR, type(uint256).max);
        console.log("2. Approve done");

        // Add Liquidity
        uint256 lpBefore = pair.balanceOf(TEST_USER);
        pair.addLiquidity(100 * 10**18, 100 * 10**18);
        console.log("3. Add Liquidity: 100 A + 100 B");
        console.log("   LP:", (pair.balanceOf(TEST_USER) - lpBefore) / 1e18);
        console.log("   Reserve0:", pair.reserve0() / 1e18);
        console.log("   Reserve1:", pair.reserve1() / 1e18);

        // Swap: 用 token0 换 token1
        // isToken0In = true 表示用 token0 换 token1
        uint256 bal1 = isTokenA0 ? tokenB.balanceOf(TEST_USER) : tokenA.balanceOf(TEST_USER);
        pair.swap(10 * 10**18, true);
        uint256 bal1After = isTokenA0 ? tokenB.balanceOf(TEST_USER) : tokenA.balanceOf(TEST_USER);
        console.log("4. Swap 10 token0 -> token1, received:", (bal1After - bal1) / 1e18);
        console.log("   Reserve0:", pair.reserve0() / 1e18);
        console.log("   Reserve1:", pair.reserve1() / 1e18);

        // Swap back: 用 token1 换 token0
        uint256 bal0 = isTokenA0 ? tokenA.balanceOf(TEST_USER) : tokenB.balanceOf(TEST_USER);
        pair.swap(5 * 10**18, false);
        uint256 bal0After = isTokenA0 ? tokenA.balanceOf(TEST_USER) : tokenB.balanceOf(TEST_USER);
        console.log("5. Swap 5 token1 -> token0, received:", (bal0After - bal0) / 1e18);

        console.log("6. Final - A:", tokenA.balanceOf(TEST_USER) / 1e18, "B:", tokenB.balanceOf(TEST_USER) / 1e18);
        console.log("   LP:", pair.balanceOf(TEST_USER) / 1e18);

        vm.stopBroadcast();
        console.log("=== Done ===");
    }
}