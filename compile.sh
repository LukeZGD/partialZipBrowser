#!/usr/bin/env bash
set -ex

PREFIX="/usr/local"
TLS_BACKEND="${TLS_BACKEND:-openssl}"
JOBS=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)

if [[ $(uname) == "Darwin" ]]; then
    # macOS dependencies / setup
    export MACOSX_DEPLOYMENT_TARGET=10.11
    mkdir -p tmp
    cd tmp

    git clone --filter=blob:none https://github.com/lukezgd/libgeneral
    git clone --filter=blob:none https://github.com/lukezgd/libfragmentzip

    cd libgeneral
    ./autogen.sh --disable-shared --enable-universal
    make
    sudo make install
    cd ..

    cd libfragmentzip
    export SDKDIR="$(xcrun --sdk macosx --show-sdk-path)"
    ./autogen.sh --disable-shared --enable-universal curl_CFLAGS="-I$SDKDIR/usr/include" curl_LIBS="-lcurl" libgeneral_CFLAGS="-I$PREFIX/include -stdlib=libc++" libgeneral_LIBS="-L$PREFIX/lib -lgeneral" zlib_CFLAGS="-I$SDKDIR/usr/include" zlib_LIBS="-lz"
    make
    sudo make install
    cd ..

    cd ..
    rm -rf tmp
    ./autogen.sh --enable-universal libfragmentzip_CFLAGS="-I$PREFIX/include" libfragmentzip_LIBS="-L$PREFIX/lib -lfragmentzip"
    make LIBS="-lcurl -lz"

    exit
else
    sudo apt update
    sudo apt install -y build-essential autoconf automake libtool pkg-config \
        git cmake perl libxml2-dev
fi

# Build TLS backend
if [[ $TLS_BACKEND == "openssl" ]]; then
    git clone --depth 1 https://github.com/openssl/openssl
    cd openssl

    ./Configure no-shared --prefix="$PREFIX" --libdir=lib
    make -j"$JOBS"
    sudo make install_sw

    cd ..
    rm -rf openssl

elif [[ $TLS_BACKEND == "aws-lc" ]]; then
    git clone --depth 1 https://github.com/aws/aws-lc -b v5.17.0
    cd aws-lc

    cmake -S . -B build \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DBUILD_SHARED_LIBS=OFF

    cmake --build build --parallel "$JOBS"
    sudo cmake --install build

    cd ..
    rm -rf aws-lc

else
    echo "Unsupported TLS backend: $TLS_BACKEND"
    exit 1
fi

export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/lib64/pkgconfig"
export CPPFLAGS="-I$PREFIX/include"
export LDFLAGS="-L$PREFIX/lib -L$PREFIX/lib64"

# Build curl
git clone --filter=blob:none https://github.com/curl/curl -b curl-8_24_0
cd curl

autoreconf -fi
./configure \
    --prefix="$PREFIX" \
    --disable-shared \
    --enable-static \
    --disable-werror \
    --with-openssl="$PREFIX" \
    --without-libpsl

make -j"$JOBS"
sudo make install

cd ..

# Build libplist
git clone --filter=blob:none https://github.com/libimobiledevice/libplist
cd libplist

./autogen.sh --disable-shared
make -j"$JOBS"
sudo make install

cd ..

# Build libgeneral
git clone --filter=blob:none https://github.com/tihmstar/libgeneral
cd libgeneral

./autogen.sh --disable-shared
make -j"$JOBS"
sudo make install

cd ..

# Build libfragmentzip
git clone --filter=blob:none https://github.com/tihmstar/libfragmentzip
cd libfragmentzip

./autogen.sh --disable-shared
make -j"$JOBS"
sudo make install

cd ..

rm -rf curl libplist libgeneral libfragmentzip
