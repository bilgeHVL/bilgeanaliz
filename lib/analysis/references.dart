/// Yayımlanmış çalışmaların ortalamaları. Bunlar "norm" değildir: gruplar küçük,
/// ölçüm aletleri farklı (sıçrama matı, fotosel) ve Türk sporculardan değildir.
class RefRow {
  final String group;
  final String value;
  final int minAge;
  final int maxAge;
  const RefRow(this.group, this.value, this.minAge, this.maxAge);
}

class RefTable {
  final String title;
  final String note;
  final String source;
  final List<RefRow> rows;
  const RefTable(this.title, this.note, this.source, this.rows);
}

const String _age = 'PMC8431619: 71 masa tenisçi (61 erkek, 10 kadın; cinsiyet ayrılmamış)';
const String _youth = 'PMC10714006: 352 genç masa tenisçi, 9-13 yaş (İspanya)';
const String _elite = 'PMC9105729: 48 elit yetişkin masa tenisçi';

List<RefRow> _groups(List<String> v) => [
      RefRow('12 yaş altı', v[0], 0, 11),
      RefRow('14 yaş altı', v[1], 12, 13),
      RefRow('16 yaş altı', v[2], 14, 15),
      RefRow('20 yaş altı', v[3], 16, 19),
      RefRow('Büyükler 20-30', v[4], 20, 30),
      RefRow('30 yaş üstü', v[5], 31, 99),
    ];

List<RefRow> _jumpRows(List<String> youth, String men, String women) => [
      for (var i = 0; i < 5; i++) RefRow('${9 + i} yaş (E / K)', youth[i], 9 + i, 9 + i),
      RefRow('Elit erkek', men, 19, 99),
      RefRow('Elit kadın', women, 19, 99),
    ];

/// [type] ölçüm türü, [variant] sıçrama tipi. Referans yoksa boş liste.
List<RefTable> referencesFor(String type, [String variant = '']) {
  switch (type) {
    case 'jump':
      if (variant == 'Kollu') {
        return [
          RefTable('Kollu sıçrama (cm)', 'Optojump ile ölçüm.', _age,
              _groups(['22,8', '28,4', '36,3', '39,6', '35,6', '34,2'])),
        ];
      }
      if (variant == 'SJ') {
        return [
          RefTable('SJ (cm)', 'Sıçrama matı ile ölçüm.', '$_youth; $_elite',
              _jumpRows(['17,7 / 17,6', '19,0 / 18,5', '21,0 / 20,2', '22,8 / 22,5', '24,2 / 22,6'], '32,8', '23,7')),
        ];
      }
      return [
        RefTable('CMJ (cm)', 'Sıçrama matı ile ölçüm.', '$_youth; $_elite',
            _jumpRows(['20,8 / 21,7', '21,6 / 20,9', '24,3 / 23,7', '26,1 / 25,4', '27,6 / 25,6'], '35,7', '27,2')),
      ];
    case 'longjump':
      return [
        RefTable('Durarak uzun atlama (m)', 'Kol serbest; başlangıç çizgisinden iniş topuğuna.', _age,
            _groups(['1,49', '1,72', '2,01', '2,15', '2,09', '2,01'])),
      ];
    case 'sprint':
      if (variant.isNotEmpty && variant != '10,0 m') return const [];
      return [
        RefTable('10 m sprint (sn)', 'Fotosel; çizginin 0,5 m gerisinden çıkış.', _age,
            _groups(['2,11', '2,01', '1,85', '1,81', '1,83', '1,94'])),
        RefTable('İlk 5 m (sn)', 'Aynı testte.', _age, _groups(['1,21', '1,13', '1,04', '1,04', '1,05', '1,11'])),
      ];
    case 'lateral':
      if (variant.isNotEmpty && variant != '5,0 m') return const [];
      return [
        const RefTable(
            '5 m yana çıkış, ışıktan fotosele (sn)',
            'Baskın / zayıf taraf. Özgün testte ışık uyaranı ve fotosel var; telefon sonucu birebir kıyaslanamaz.',
            _elite,
            [RefRow('Elit erkek', '1,91 / 1,94', 19, 99), RefRow('Elit kadın', '2,18 / 2,21', 19, 99)]),
      ];
    case 'sitreach':
      return [
        RefTable('Otur-uzan (cm)', 'Sıfır noktası ayak tabanı; eksi değer ayaklara yetişememek.', _age,
            _groups(['2,0', '2,4', '3,9', '4,8', '1,6', '-1,3'])),
      ];
    case 'shuttle':
      return [
        const RefTable('20 m mekik, koşulan mesafe (m)', 'Erkek / kız.', _youth, [
          RefRow('9 yaş', '658 / 503', 9, 9),
          RefRow('10 yaş', '813 / 564', 10, 10),
          RefRow('11 yaş', '1068 / 706', 11, 11),
          RefRow('12 yaş', '1033 / 798', 12, 12),
          RefRow('13 yaş', '1178 / 887', 13, 13),
        ]),
      ];
    default:
      return const [];
  }
}
