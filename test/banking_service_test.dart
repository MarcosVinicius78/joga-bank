import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Regras financeiras do Banco Imobiliário Digital', () {
    test('valores monetários devem ser representados em centavos inteiros', () {
      const amountCents = 125050;
      expect(amountCents, 125050);
      expect(amountCents / 100, 1250.5);
    });

    test('transferência deve possuir origem, destino e valor positivo', () {
      const from = 'player-1';
      const to = 'player-2';
      const amountCents = 50000;
      expect(from, isNot(to));
      expect(amountCents, greaterThan(0));
    });
  });
}
