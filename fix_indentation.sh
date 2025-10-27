#!/bin/bash
# Fix user_data indentation issue in main.tf
# Remove 14 leading spaces from user_data blocks

# Backup first
cp main.tf main.tf.backup-indent

# Fix Web Server user_data (lines 796-919)
sed -i '' '796,919s/^              //' main.tf

# Fix App Server user_data (lines 949-1270)  
sed -i '' '949,1270s/^              //' main.tf

# Fix DB Server user_data (lines 1296-1680)
sed -i '' '1296,1680s/^              //' main.tf

echo "✅ Fixed indentation in user_data blocks"
echo "Backup saved as: main.tf.backup-indent"

