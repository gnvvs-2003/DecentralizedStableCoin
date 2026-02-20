# FUZZ TESTING
Fuzz testing is when you supply random data to a system in an attempt to break or make the test cases fail

> Example

`MyContract.sol`

```sol
contract MyContract{
    uint256 public shouldAlwaysBeZero = 0; // invariant
    uint256 hiddenValue = 0;
    function doStuff(uint256 data) public{
        if(data == 2){
            shouldAlwaysBeZero = 1;
        }
    }
}
```
To make the invariant to become 2 or non zero we have to pass the data parameter to 2(data = 2) by fuzz testing

`FuzzTest.t.sol`

```sol
function test__alwaysBeZero() external{ // normal uint test case
    uint256 data = 0;
    myContract.doStuff(data);
    assert(myContract.shouldAlwaysBeZero() == 0); // test case passes
}
// Now moving to fuzz testing
function test__alwaysBeZeroUsingFuzzTesting(uint256 data) external{
    myContract.doStuff(data);
    assert(myContract.shouldAlwaysBeZero() == 0); // test fails
}
```

Important properties of fuzz testing are `runs` and `depth`
runs : How many random inputs are provided for our fuzz testing

## Handler Based Fuzz Testing
The Handler based fuzz testing allow us to configure aspects of a contract state before our tests run, as well as set targets for the functions we are fuzzing
