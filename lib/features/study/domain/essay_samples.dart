import 'catalog.dart';

/// Exemplos de treino associados às propostas da Oficina.
String? essayExampleFor(int topic) => _examples[entries('TEMAS')[topic]['t']];

const _examples = {
  'Os desafios do acesso à justiça digital no Brasil':
      '    Um processo eletrônico pode evitar que um cidadão precise viajar dezenas de quilômetros para comparecer a uma audiência. '
      'No entanto, a mesma ferramenta pode representar uma barreira para quem não tem conexão estável. '
      'A modernização da Justiça precisa, portanto, combinar eficiência tecnológica e igualdade de acesso.\n'
      '    A primeira dificuldade é a desigualdade de condições para utilizar os serviços digitais. '
      'Quem compartilha um celular com a família, por exemplo, pode não conseguir acompanhar uma audiência em horário comercial. '
      'Nesse cenário, exigir exclusivamente o atendimento remoto compromete o exercício de um direito que deveria ser universal.\n'
      '    Para enfrentar o problema, os tribunais podem oferecer salas de atendimento presencial, com equipamentos e orientação de servidores preparados. '
      'Esses espaços permitem que o usuário aprenda a consultar o processo e participar dos atos sem depender de terceiros para acessar informações pessoais. '
      'A inclusão deve abranger também quem necessita de recursos de acessibilidade.\n'
      '    Por fim, cabe aos órgãos de Justiça acompanhar a adesão aos canais de atendimento e ouvir os cidadãos que encontraram dificuldades. '
      'Ao corrigir os obstáculos identificados e preservar o atendimento presencial, a tecnologia poderá ampliar o acesso à Justiça e reduzir custos de maneira equitativa.',
  'Saúde mental e qualidade do serviço público':
      '    A qualidade do serviço público depende das condições em que as equipes realizam seu trabalho. '
      'Quando a pressão por resultados convive com a falta de pessoal e a ausência de apoio, o desgaste pode afetar tanto o servidor como a população atendida. '
      'Por isso, cuidar da saúde mental deve fazer parte da gestão cotidiana dos órgãos.\n'
      '    Um dos problemas é a distribuição desigual de tarefas. '
      'Se uma unidade recebe mais solicitações sem contar com uma equipe proporcional, os profissionais podem precisar trabalhar continuamente sob pressão. '
      'A sobrecarga dificulta a concentração e aumenta a chance de erros, o que gera retrabalho e prolonga as filas.\n'
      '    Além de reorganizar as atividades, a administração pode oferecer canais de escuta com privacidade e acompanhamento especializado. '
      'Esses canais devem funcionar de maneira acessível, para que os servidores relatem dificuldades sem receio de constrangimento. '
      'A participação das equipes na revisão dos fluxos também contribui para antecipar problemas.\n'
      '    Cabe aos gestores estabelecer metas compatíveis com os recursos disponíveis e avaliar periodicamente a carga de trabalho e os afastamentos. '
      'Com planejamento, diálogo e acesso ao apoio necessário, é possível construir um ambiente mais saudável e prestar um serviço público mais confiável.',
  'Mobilidade urbana e o direito à cidade':
      '    A possibilidade de circular pela cidade influencia o acesso ao trabalho, à escola e aos serviços públicos. '
      'Uma pessoa que passa várias horas por dia em deslocamento dispõe de menos tempo para estudar, descansar e conviver com a família. '
      'Assim, a mobilidade urbana deve ser tratada como condição para o exercício de direitos.\n'
      '    A concentração de empregos e serviços em áreas centrais aumenta a dependência do transporte coletivo para os moradores das periferias. '
      'Quando os horários dos ônibus são irregulares ou não há integração entre trajetos, compromissos simples exigem longos períodos de espera. '
      'O problema atinge especialmente quem tem menor capacidade de escolher outro meio de transporte.\n'
      '    Uma política de mobilidade pode combinar linhas integradas, calçadas acessíveis e planejamento baseado nas necessidades da população. '
      'Por exemplo, a consulta aos moradores sobre os horários de maior demanda ajuda a evitar trajetos que atendem apenas parte dos trabalhadores. '
      'A localização de equipamentos públicos nos bairros também reduz deslocamentos desnecessários.\n'
      '    Portanto, as prefeituras devem planejar o transporte de forma articulada com as políticas de habitação e serviços, acompanhar tempos de espera e ouvir os usuários. '
      'Ao aproximar as oportunidades das pessoas, a cidade se torna mais acessível e amplia a participação de seus habitantes.',
  'Desinformação e participação democrática':
      '    As redes digitais permitem que os cidadãos acompanhem debates públicos e expressem suas opiniões com rapidez. '
      'Contudo, a circulação de informações falsas pode dificultar decisões conscientes e enfraquecer o diálogo democrático. '
      'É necessário ampliar o acesso a informações confiáveis e desenvolver a capacidade de avaliar criticamente o conteúdo recebido.\n'
      '    Uma mensagem que desperta indignação pode ser compartilhada antes que seu destinatário confira a origem dos dados. '
      'Quando esse comportamento se repete, versões distorcidas de um acontecimento ganham visibilidade e interferem nas discussões coletivas. '
      'A confiança se deteriora, tornando mais difícil distinguir divergências legítimas de acusações sem fundamento.\n'
      '    Para enfrentar essa situação, as escolas e os espaços de formação comunitária podem promover atividades de educação midiática. '
      'Em um exercício, os participantes comparam fontes diferentes, localizam a data de publicação e identificam quais afirmações possuem evidências verificáveis. '
      'Os órgãos públicos também podem facilitar o acesso a dados que expliquem suas decisões.\n'
      '    Dessa forma, a educação crítica e a transparência institucional devem caminhar juntas. '
      'Com oportunidades de aprender, consultar documentos e dialogar sobre as evidências, os cidadãos terão melhores condições de participar das decisões democráticas.',
};
