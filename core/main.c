/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   main.c                                             :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: tisilva <tisilva@student.42lisboa.com>     +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/27 08:17:46 by tisilva           #+#    #+#             */
/*   Updated: 2026/11/27 08:36:17 by tisilva          ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "push_swap.h"

static void	algorithm(t_data *data)
{
	if (stacksize(data->a) <= 5)
	{
		data->algorithm = SMALL;
		small_algorithm(data);
		return ;
	}
	if (!is_sorted(data->a))
	{
		normalize(data);
		select_algorithm(data);
	}
	else if (data->options.flag == NONE
		|| data->options.flag == ADAPTIVE)
		data->algorithm = SIMPLE;
	else
		data->algorithm = data->options.flag;
}

int	main(int argc, char **argv)
{
	t_data	data;

	data = (t_data){0};
	if (argc < 2)
		return (0);
	if (parse_args(argc, argv, &data))
	{
		free_stack(&data.a);
		write(2, "Error\n", 6);
		return (1);
	}
	data.disorder = compute_disorder(data.a);
	algorithm(&data);
	select_bench(&data);
	free_all(&data.a, &data.b);
	return (0);
}
