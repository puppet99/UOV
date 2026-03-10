CC  ?= clang
CXX ?= clang++
NVCC ?= nvcc
LD  = $(CC)

PROJ = ref


SRC_DIR  = ./src
UTIL_DIR = ./utils



CFLAGS   := -O3 $(CFLAGS) -std=c99 -Wall -Wextra -Wpedantic -Werror -fno-omit-frame-pointer
CXXFLAGS := -O3 $(CPPFLAGS) -Wall -Wextra -fno-exceptions -fno-rtti -nostdinc+
INCPATH  := -I/usr/local/include -I/opt/local/include -I/usr/include -I$(SRC_DIR) -I$(UTIL_DIR) -Iunit_tests -Ibenchmark
LIBS     += -lcrypto -lcudart
NVCCFLAGS := -O3 -arch=sm_86
LIBPATH += -L/usr/local/cuda/lib64
# OpenMP support added to compilation flags

CUDA_OBJECTS = $(SRC_DIR)/parallel_matrix_op_cuda.o $(SRC_DIR)/prng_cuda.o


ifdef ASAN
CFLAGS  += -fsanitize=address -fno-sanitize-recover=all
LDFLAGS += -fsanitize=address -fno-sanitize-recover=all
endif

ifdef UBSAN
CFLAGS  += -fsanitize=undefined -fno-sanitize-recover=all
LDFLAGS += -fsanitize=undefined -fno-sanitize-recover=all
endif


SRC_EXT_DIRS  = ./src
INCPATH      += -I./src


CFLAGS    += -D_BLAS_UINT64_
CXXFLAGS  += -D_BLAS_UINT64_


ifeq ($(PARAM),1)
CFLAGS    += -D_MUL_WITH_MULTAB_
CXXFLAGS  += -D_MUL_WITH_MULTAB_
endif


SRCS    :=  $(foreach dir, $(SRC_EXT_DIRS), $(wildcard  $(dir)/*.c) )
SRCS    +=  $(wildcard $(SRC_DIR)/*.c)   $(wildcard $(UTIL_DIR)/*.c)

SRCS_O         :=  $(SRCS:.c=.o)
SRCS_O_NOTDIR  :=  $(notdir $(SRCS_O))


ifdef PARAM
ifeq ($(PARAM),3)
CFLAGS    += -D_OV256_112_44
CXXFLAGS  += -D_OV256_112_44
else ifeq ($(PARAM),4)
CFLAGS    += -D_OV256_184_72
CXXFLAGS  += -D_OV256_184_72
else
CFLAGS    += -D_OV256_244_96
CXXFLAGS  += -D_OV256_244_96
endif
else
PARAM=3
endif


CFLAGS += -D_OV_CLASSIC
CXXFLAGS += -D_OV_CLASSIC



OBJ = $(SRCS_O_NOTDIR) $(CUDA_OBJECTS)


EXE= uov-test

ifdef DEBUG
        CFLAGS+=  -D_DEBUG_ -g
        CXXFLAGS+= -D_DEBUG_ -g
endif

ifdef KAT
	CFLAGS       += -D_NIST_KAT_
	CXXFLAGS     += -D_NIST_KAT_
	SRC_EXT_DIRS += ./utils/nistkat
	INCPATH      += -I./utils/nistkat
	OBJ          += rng.o
	EXE          += PQCgenKAT_sign
endif

ifdef GPROF
	CFLAGS += -pg
	CXXFLAGS += -pg
	LDFLAGS += -pg
endif

ifdef VALGRIND
	CFLAGS   += -D_VALGRIND_ #-g
	CXXFLAGS += -D_VALGRIND_ #-g
	CFLAGS   := $(CFLAGS:-O%=-O1)
	CXXFLAGS := $(CXXFLAGS:-O%=-O1)
endif


.INTERMEDIATE:  $(OBJ)

.PHONY: all tests tables clean format

all: $(EXE)
# 编译CUDA源文件


%-test: $(OBJ) %-test.o
	$(LD) $(LDFLAGS) $(LIBPATH) -o $@ $^ $(LIBS)

%-benchmark: $(OBJ) %-benchmark.o
	$(LD) $(LDFLAGS) $(LIBPATH) -o $@ $^ $(LIBS)

PQCgenKAT_sign: $(OBJ) PQCgenKAT_sign.o
	$(LD) $(LDFLAGS) $(LIBPATH) -o $@ $^ $(LIBS)

PQCgenKAT_sign.o: nist-submission-project/PQCgenKAT_sign.c
	$(CC) $(CFLAGS) $(INCPATH) -c $<

%.o: $(SRC_DIR)/%.c
	$(CC) $(CFLAGS) $(INCPATH) -c $<

%.o: $(UTIL_DIR)/%.c
	$(CC) $(CFLAGS) $(INCPATH) -c $<

# $(SRC_DIR)/parallel_matrix_op_cuda.o: $(SRC_DIR)/parallel_matrix_op_cuda.cu $(SRC_DIR)/parallel_matrix_op_cuda.h
# 	$(NVCC) $(NVCCFLAGS) $(LIBPATH) -c $< -o $@

%.o: %.cu
	$(NVCC) $(NVCCFLAGS) $(LIBPATH) -c $< -o $@

%.o: test/%.c
	$(CC) $(CFLAGS) $(INCPATH) -c $<

m1cycles.o: benchmark/m1cycles.c
	$(CC) $(CFLAGS) $(INCPATH) -c $<

%.s: test/%.c
	$(CC) $(CFLAGS) $(INCPATH) -S -c $<


define GEN_O
%.o: $(1)/%.c
	$(CC) $(CFLAGS) $(INCPATH) -c $$<
endef
$(foreach dir, $(SRC_EXT_DIRS), $(eval $(call GEN_O,$(dir))))


%.o: %.c
	$(CC) $(CFLAGS) $(INCPATH) -c $<

%.o: %.cpp
	$(CXX) $(CXXFLAGS) $(INCPATH) -c $<

test: uov-test
	./uov-test



check-NISTKAT: PQCgenKAT_sign
	./check-vector.sh $(PARAM)

tests:
	cd tests; make

tables:
	cd supplement; make

valgrind: sign_api-test
	valgrind --leak-check=yes --track-origins=yes -s ./sign_api-test

format:
	astyle --project src/*.[chs] src/**/*.[chs] utils/*.[chs] utils/**/*.[chs] unit_tests/*.[chs] benchmark/*.[chs]

clean:
	-rm -f *.o *-test *-benchmark massif.out.* *.req *.rsp PQCgenKAT_sign $(EXE);
