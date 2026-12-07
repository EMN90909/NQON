// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity ^0.8.20;

/// @title NQON on-chain lexical validator
contract NqonValidator {
    function validate(bytes calldata data) external pure returns (bool) {
        uint256 i = 0;
        uint256 n = data.length;
        while (i < n) {
            bytes1 c = data[i];
            if (c == " " || c == "\t" || c == "\n" || c == "\r") { i++; continue; }
            if (c == "/" && i + 1 < n && data[i + 1] == "/") {
                i += 2;
                while (i < n && data[i] != "\n") i++;
                continue;
            }
            // Key
            if (c == "\"") {
                i++;
                while (i < n && data[i] != "\"") {
                    if (data[i] == "\\") i++;
                    i++;
                }
                if (i >= n) return false;
                i++;
            } else {
                if (!((c >= "A" && c <= "Z") || (c >= "a" && c <= "z") || c == "_")) return false;
                i++;
                while (i < n) {
                    bytes1 k = data[i];
                    if ((k >= "A" && k <= "Z") || (k >= "a" && k <= "z") || (k >= "0" && k <= "9") || k == "_" || k == "-") i++;
                    else break;
                }
            }
            while (i < n && (data[i] == " " || data[i] == "\t")) i++;
            if (i >= n) return false;
            if (data[i] == "=") {
                i++;
                while (i < n && (data[i] == " " || data[i] == "\t")) i++;
                if (i >= n) return false;
                if (data[i] == "\"") {
                    i++;
                    while (i < n && data[i] != "\"") {
                        if (data[i] == "\\") i++;
                        i++;
                    }
                    if (i >= n) return false;
                    i++;
                } else {
                    uint256 start = i;
                    while (i < n && data[i] != " " && data[i] != "\t" && data[i] != "\n" && data[i] != "\r" && data[i] != ",") i++;
                    if (i == start) return false;
                }
            } else if (data[i] == "{") {
                uint256 depth = 1;
                i++;
                while (i < n && depth > 0) {
                    if (data[i] == "{") depth++;
                    else if (data[i] == "}") depth--;
                    i++;
                }
                if (depth != 0) return false;
            } else {
                return false;
            }
            while (i < n && (data[i] == " " || data[i] == "\t" || data[i] == ",")) i++;
        }
        return true;
    }
}
