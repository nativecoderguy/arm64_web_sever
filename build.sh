#!/bin/bash

# Exit immediately if a command exits with a non-zero status.
set -e

# Define filenames
SRC_FILE="hello_server.s"
OBJ_FILE="hello_server.o"
EXEC_FILE="hello_server"

echo "Assembling $SRC_FILE..."
as -o $OBJ_FILE $SRC_FILE

echo "Linking $OBJ_FILE..."
ld -o $EXEC_FILE $OBJ_FILE -lSystem -syslibroot $(xcrun --show-sdk-path) -arch arm64

echo "Build successful! Run with: ./$EXEC_FILE"
