// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

/* ============================================
   Solidity 语法学习：通过手写 AMM 理解 DeFi
   ============================================
   
   学习目标：
   1. 理解 x * y = k 恒定乘积公式
   2. 掌握 swap、添加/移除流动性的实现
   3. 理解滑点、无常损失
   ============================================ */

// ============================================
// 第一部分：基础代币合约
// ============================================

/**
 * @title SimpleToken
 * @dev 简单的 ERC20 代币，用于 AMM 测试
 * 
 * Solidity 语法点：
 * - contract 定义
 * - mapping 映射
 * - event 事件
 * - msg.sender 全局变量
 */
contract SimpleToken {
    string public name;
    string public symbol;
    uint8 public decimals;
    uint256 public totalSupply;

    // address => uint256 的映射，存储每个地址的余额
    mapping(address => uint256) public balanceOf;
    
    // 双重映射：owner => (spender => amount)，存储授权额度
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    /**
     * @dev 构造函数，部署时初始化代币信息
     */
    constructor(
        string memory _name,
        string memory _symbol,
        uint8 _decimals,
        uint256 _totalSupply
    ) {
        name = _name;
        symbol = _symbol;
        decimals = _decimals;
        totalSupply = _totalSupply;
        
        // msg.sender 是全局变量，表示调用这个函数的地址
        // 将所有代币给部署者
        balanceOf[msg.sender] = _totalSupply;
    }

    /**
     * @dev 转账功能
     */
    function transfer(address to, uint256 amount) public returns (bool) {
        require(to != address(0), "Transfer to zero address");
        require(balanceOf[msg.sender] >= amount, "Insufficient balance");

        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;

        emit Transfer(msg.sender, to, amount);
        return true;
    }

    /**
     * @dev 授权功能
     */
    function approve(address spender, uint256 amount) public returns (bool) {
        require(spender != address(0), "Approve to zero address");

        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    /**
     * @dev 从他人账户转账（需要先授权）
     */
    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        require(to != address(0), "Transfer to zero address");
        require(balanceOf[from] >= amount, "Insufficient balance");
        require(allowance[from][msg.sender] >= amount, "Insufficient allowance");

        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        allowance[from][msg.sender] -= amount;

        emit Transfer(from, to, amount);
        return true;
    }
}

// ============================================
// 第二部分：AMM Pair 合约（交易对）
// ============================================

/**
 * @title AMMPair
 * @dev 恒定乘积 AMM 交易对合约
 * 
 * 核心公式：x * y = k
 * - x: token0 的数量
 * - y: token1 的数量
 * - k: 恒定值（添加/移除流动性时变化，swap 时保持不变）
 * 
 * Solidity 语法点：
 * - 库函数（library）
 * - 自定义错误（error）
 * - 修饰器（modifier）
 * - 事件索引（indexed）
 * - 溢出处理（SafeMath 或 unchecked）
 */
contract AMMPair {
    // ========== 状态变量 ==========
    address public token0;
    address public token1;
    
    // 储备量
    uint256 public reserve0;
    uint256 public reserve1;
    
    // LP Token 总量（代表总流动性）
    uint256 public totalSupply;
    
    // 每个地址持有的 LP Token 数量
    mapping(address => uint256) public balanceOf;

    // ========== 事件 ==========
    event Mint(address indexed sender, uint256 amount0, uint256 amount1);
    event Burn(address indexed sender, uint256 amount0, uint256 amount1, address indexed to);
    event Swap(
        address indexed sender, 
        uint256 amount0In, 
        uint256 amount1In, 
        uint256 amount0Out, 
        uint256 amount1Out,
        address indexed to
    );
    event Sync(uint256 reserve0, uint256 reserve1);

    // ========== 错误定义 ==========
    error InsufficientLiquidity();
    error InsufficientAmount();
    error InsufficientOutputAmount();
    error InvalidPath();

    /**
     * @dev 构造函数，设置两个代币地址
     */
    constructor(address _token0, address _token1) {
        // 安全检查：确保两个代币地址不同
        require(_token0 != _token1, "AMMPair: IDENTICAL_ADDRESSES");
        token0 = _token0;
        token1 = _token1;
    }

    // ========== 私有函数 ==========

    /**
     * @dev 更新储备量
     * 
     * Solidity 语法点：
     * - 在合约中直接从 ERC20 合约读取余额
     * - balanceOf 是 mapping，可以直接调用
     */
    function _update() private {
        // 获取当前合约持有的代币余额
        // SimpleToken(token0).balanceOf(address(this)) 调用其他合约的函数
        reserve0 = SimpleToken(token0).balanceOf(address(this));
        reserve1 = SimpleToken(token1).balanceOf(address(this));
        
        emit Sync(reserve0, reserve1);
    }

    /**
     * @dev 铸造 LP Token
     * @param to 接收地址
     * @param liquidity 要铸造的数量
     */
    function _mint(address to, uint256 liquidity) private {
        balanceOf[to] += liquidity;
        totalSupply += liquidity;
    }

    /**
     * @dev 燃烧 LP Token
     * @param from 来源地址
     * @param liquidity 要燃烧的数量
     */
    function _burn(address from, uint256 liquidity) private {
        require(balanceOf[from] >= liquidity, "Insufficient LP balance");
        balanceOf[from] -= liquidity;
        totalSupply -= liquidity;
    }

    // ========== 核心功能函数 ==========

    /**
     * @dev 添加流动性
     * 
     * 原理：
     * 1. 用户存入 amount0 的 token0 和 amount1 的 token1
     * 2. 按存款比例铸造 LP Token 给用户
     * 3. 新的 k 值 = (reserve0 + amount0) * (reserve1 + amount1)
     * 
     * @param amount0Desired 用户想存的 token0 数量
     * @param amount1Desired 用户想存的 token1 数量
     * @return amount0 实际存入的 token0 数量
     * @return amount1 实际存入的 token1 数量
     * 
     * Solidity 语法点：
     * - returns 多返回值
     * - 内存变量 memory
     * - 溢出保护（使用 + 而非 SafeMath，因为 Solidity 0.8+ 自动检查溢出）
     */
    function addLiquidity(
        uint256 amount0Desired,
        uint256 amount1Desired
    ) external returns (uint256 amount0, uint256 amount1) {
        // 1. 从用户那里转现代币到合约
        // msg.sender 是调用者，address(this) 是当前合约地址
        SimpleToken(token0).transferFrom(msg.sender, address(this), amount0Desired);
        SimpleToken(token1).transferFrom(msg.sender, address(this), amount1Desired);

        // 2. 更新储备量
        _update();

        // 3. 计算需要铸造的 LP Token 数量
        // 第一次添加流动性时：liquidity = sqrt(amount0 * amount1)
        // 后续添加时：按比例计算
        uint256 liquidity;
        if (totalSupply == 0) {
            // 首次添加：liquidity = sqrt(amount0 * amount1)
            liquidity = sqrt(amount0Desired * amount1Desired);
        } else {
            // 按存款比例计算
            liquidity = (amount0Desired * totalSupply) / reserve0;
            uint256 liquidityB = (amount1Desired * totalSupply) / reserve1;
            if (liquidity > liquidityB) {
                liquidity = liquidityB;
            }
        }
        
        amount0 = amount0Desired;
        amount1 = amount1Desired;
        
        _mint(msg.sender, liquidity);
        
        emit Mint(msg.sender, amount0, amount1);
        
        _update();
    }

    /**
     * @dev 移除流动性
     * 
     * 原理：
     * 1. 用户销毁 LP Token
     * 2. 按 LP 持有比例返还 token0 和 token1
     * 
     * @param liquidity 要移除的流动性数量
     * @return amount0 获得的 token0 数量
     * @return amount1 获得的 token1 数量
     */
    function removeLiquidity(
        uint256 liquidity
    ) external returns (uint256 amount0, uint256 amount1) {
        // 1. 计算应返还的代币数量（按比例）
        // 这里简化：按 liquidity 占 totalSupply 的比例返还
        amount0 = (reserve0 * liquidity) / totalSupply;
        amount1 = (reserve1 * liquidity) / totalSupply;
        
        // 2. 燃烧 LP Token
        _burn(msg.sender, liquidity);
        
        // 3. 转近代币给用户
        SimpleToken(token0).transfer(msg.sender, amount0);
        SimpleToken(token1).transfer(msg.sender, amount1);
        
        emit Burn(msg.sender, amount0, amount1, msg.sender);
        
        _update();
    }

    /**
     * @dev 代币交换
     * 
     * 恒定乘积公式：x * y = k
     * 
     * 假设：swap token0 -> token1
     * - 输入 dx 的 token0
     * - 输出 dy 的 token1
     * - (x + dx) * (y - dy) = k
     * - dy = y - (k / (x + dx))
     * - dy = (x * y - (x + dx) * y) / (x + dx)
     * - dy = dx * y / (x + dx)
     * 
     * @param amountIn 输入的代币数量
     * @param isToken0In 是否用 token0 交换（false 则用 token1）
     * @return dx 输入的代币地址
     * @return dy 输出的代币地址
     * 
     * Solidity 语法点：
     * - 三元运算符
     * - 精度处理（除法精度损失）
     */
    function swap(
        uint256 amountIn,
        bool isToken0In
    ) external returns (uint256 dx, uint256 dy) {
        require(amountIn > 0, "Amount in is zero");
        
        // 确定输入输出
        // isToken0In = true 表示用 token0 换 token1
        address tokenIn = isToken0In ? token0 : token1;
        address tokenOut = isToken0In ? token1 : token0;
        // reserveIn 是输入代币的储备，reserveOut 是输出代币的储备
        uint256 reserveIn = isToken0In ? reserve0 : reserve1;
        uint256 reserveOut = isToken0In ? reserve1 : reserve0;
        
        // 1. 转输入代币到合约
        SimpleToken(tokenIn).transferFrom(msg.sender, address(this), amountIn);
        
        // 2. 计算输出数量（恒定乘积公式）
        // dy = (amountIn * reserveOut) / reserveIn
        // 注意：这里简化了，实际还有手续费计算
        
        // 更新储备量以获取最新余额
        uint256 balanceIn = isToken0In 
            ? SimpleToken(token0).balanceOf(address(this))
            : SimpleToken(token1).balanceOf(address(this));
        uint256 balanceOut = isToken0In 
            ? SimpleToken(token1).balanceOf(address(this))
            : SimpleToken(token0).balanceOf(address(this));
        
        // 计算输出金额
        // dy = (balanceIn - reserveIn) * reserveOut / reserveIn
        uint256 amountInWithFee = (balanceIn - reserveIn) * 997 / 1000; // 0.3% 手续费
        dy = (amountInWithFee * reserveOut) / (reserveIn * 1000 / 997 + amountInWithFee);
        
        require(dy > 0 && dy < reserveOut, "Invalid output amount");
        
        // 3. 转输出代币给用户
        SimpleToken(tokenOut).transfer(msg.sender, dy);
        
        emit Swap(msg.sender, 
            isToken0In ? amountIn : 0, 
            isToken0In ? 0 : amountIn, 
            isToken0In ? 0 : dy, 
            isToken0In ? dy : 0, 
            msg.sender
        );
        
        _update();
    }

    /**
     * @dev 计算平方根（用于首次添加流动性时计算 LP 数量）
     */
    function sqrt(uint256 x) internal pure returns (uint256) {
        if (x == 0) return 0;
        uint256 z = (x + 1) / 2;
        uint256 y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
        return y;
    }

    /**
     * @dev 获取当前价格（简化版）
     */
    function getPrice() external view returns (uint256 price0, uint256 price1) {
        if (reserve0 == 0 || reserve1 == 0) {
            return (0, 0);
        }
        // price0 = reserve1 / reserve0（1 个 token0 值多少 token1）
        price0 = reserve1 * 1e18 / reserve0;
        // price1 = reserve0 / reserve1（1 个 token1 值多少 token0）
        price1 = reserve0 * 1e18 / reserve1;
    }
}

// ============================================
// 第三部分：AMM Factory 工厂合约
// ============================================

/**
 * @title AMMFactory
 * @dev 工厂合约，用于创建交易对
 * 
 * 原理：
 * - 每两个代币组合对应一个 Pair 合约
 * - 工厂合约保存映射关系，方便查找已有的交易对
 * 
 * Solidity 语法点：
 * - create2 部署（可选，用于确定性的 Pair 地址）
 * - 不可变量（immutable）
 * - 权限控制（onlyOwner 等）
 */
contract AMMFactory {
    // 每个代币对 -> Pair 地址的映射
    mapping(address => mapping(address => address)) public getPair;
    
    // 所有创建的 Pair 地址列表
    address[] public allPairs;
    
    // 事件
    event PairCreated(address indexed token0, address indexed token1, address pair, uint256 allPairsLength);

    /**
     * @dev 创建新的交易对
     * @param tokenA 代币 A 地址
     * @param tokenB 代币 B 地址
     * @return pair 新创建的 Pair 合约地址
     */
    function createPair(address tokenA, address tokenB) external returns (address pair) {
        // 1. 参数校验
        require(tokenA != tokenB, "Identical tokens");
        
        // 2. 确保交易对不存在
        require(getPair[tokenA][tokenB] == address(0), "Pair exists");
        
        // 3. 按大小排序地址（确保 token0 < token1）
        (address token0, address token1) = tokenA < tokenB 
            ? (tokenA, tokenB) 
            : (tokenB, tokenA);
        
        // 4. 部署新的 Pair 合约
        // new AMMPair(...) 会在区块链上创建新合约
        pair = address(new AMMPair(token0, token1));
        
        // 5. 保存映射关系
        getPair[token0][token1] = pair;
        getPair[token1][token0] = pair; // 双向映射，方便查询
        allPairs.push(pair);
        
        emit PairCreated(token0, token1, pair, allPairs.length);
    }

    /**
     * @dev 获取所有交易对的数量
     */
    function allPairsLength() external view returns (uint256) {
        return allPairs.length;
    }
}