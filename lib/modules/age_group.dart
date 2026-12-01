/// As duas faixas de idade do app (decididas em docs/PROPOSTA-FAIXA-ETARIA.md):
/// quem ainda não lê (4 e 5 anos) e quem está começando a ler e já conta e soma
/// (6 e 7 anos).
///
/// A faixa só muda o que aparece primeiro na Home e o nível onde cada jogo
/// começa. Nada fica proibido.
enum AgeGroup {
  /// 4 e 5 anos (e menos, se a criança for mais nova)
  early,

  /// 6 e 7 anos (e mais, se a criança for mais velha)
  reader,
}

extension AgeGroupLabel on AgeGroup {
  /// Como a Área dos pais mostra a faixa
  String get label => switch (this) {
    AgeGroup.early => '4 e 5 anos',
    AgeGroup.reader => '6 e 7 anos',
  };
}

/// A faixa de uma idade: até 5 anos é a primeira; 6 ou mais, a segunda.
AgeGroup ageGroupFor(int age) => age <= 5 ? AgeGroup.early : AgeGroup.reader;

/// Idade em anos completos no dia [today]. Quem nasceu em 29 de fevereiro faz
/// aniversário em 1º de março nos anos que não são bissextos.
int ageOn(DateTime birthDate, DateTime today) {
  var age = today.year - birthDate.year;
  final beforeBirthday =
      today.month < birthDate.month ||
      (today.month == birthDate.month && today.day < birthDate.day);
  if (beforeBirthday) age--;
  return age;
}

/// "5 anos", "1 ano"
String ageText(int age) => '$age ${age == 1 ? 'ano' : 'anos'}';
