OCAMLOPT = ocamlopt
TARGET   = test
SRC      = utils.ml read_app_list.ml

.PHONY: all run clean

all: $(TARGET)

$(TARGET): $(SRC)
	$(OCAMLOPT) -o $@ $<

run: $(TARGET)
	./$(TARGET)

clean:
	rm -f $(TARGET) *.cmi *.cmx *.o
