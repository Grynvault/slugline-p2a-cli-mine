# --- Vars ---
WALLET=taproot
RUNES_ADDR="bc1pzwmykyjpc6ujyha0t9nmt7nlr8eqsgkt22w687faqrhku7edna9s7g0eyv"
PARENT_TXID="c74dd2daa7c52ef5d01f157337db41c17d38abbde5de20671eed540d235e5ad2"
SPEND_TXID="b36908e3660a1780e0cc59de8c4ffaf2f1219ce07604988b5bbc7fce45cf0180"; SPEND_VOUT=0
RUNES_SATS=330; CHANGE_SATS=330

# Load wallet + parent hex
bitcoin-cli loadwallet "$WALLET" || true
PARENT_HEX=$(tr -d '\n' < parent.hex)

# Amounts/addresses
CHANGE_ADDR=$(bitcoin-cli -rpcwallet="$WALLET" getrawchangeaddress bech32m)
RUNES_BTC=$(awk -v s="$RUNES_SATS" 'BEGIN{printf "%.8f",s/100000000}')
CHANGE_BTC=$(awk -v s="$CHANGE_SATS" 'BEGIN{printf "%.8f",s/100000000}')

# Prevouts for BOTH inputs
ANCHOR_SPK=$(bitcoin-cli decoderawtransaction "$PARENT_HEX" | jq -r '.vout[0].scriptPubKey.hex')
ANCHOR_AMT=$(bitcoin-cli decoderawtransaction "$PARENT_HEX" | jq -r '.vout[0].value')
SPK=$(bitcoin-cli gettxout "$SPEND_TXID" $SPEND_VOUT | jq -r '.scriptPubKey.hex')
AMOUNT=$(bitcoin-cli gettxout "$SPEND_TXID" $SPEND_VOUT | jq -r '.value')

# Build child v2 -> patch to v3
RAW_CHILD_V2=$(bitcoin-cli -named createrawtransaction inputs='[{"txid":"'"$PARENT_TXID"'","vout":0,"sequence":4294967293},{"txid":"'"$SPEND_TXID"'","vout":'"$SPEND_VOUT"',"sequence":4294967293}]' outputs='{"'"$RUNES_ADDR"'":'"$RUNES_BTC"',"'"$CHANGE_ADDR"'":'"$CHANGE_BTC"'}' locktime=0 replaceable=true)
RAW_CHILD_V3="03000000${RAW_CHILD_V2:8}"

# Sign with prevtxs for BOTH inputs (Taproot needs amounts+spk)
SIGNED=$(bitcoin-cli -rpcwallet="$WALLET" -named signrawtransactionwithwallet \
  hexstring="$RAW_CHILD_V3" \
  prevtxs='[
    {"txid":"'"$SPEND_TXID"'","vout":'"$SPEND_VOUT"',"scriptPubKey":"'"$SPK"'","amount":'"$AMOUNT"'},
    {"txid":"'"$PARENT_TXID"'","vout":0,"scriptPubKey":"'"$ANCHOR_SPK"'","amount":'"$ANCHOR_AMT"'}
  ]')
CHILD_HEX=$(echo "$SIGNED" | jq -r .hex)

# Package submit
bitcoin-cli -named submitpackage package="[\"$PARENT_HEX\",\"$CHILD_HEX\"]"
